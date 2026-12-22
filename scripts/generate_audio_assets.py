#!/usr/bin/env python3
"""Generate 4-track multi-genre `.ogg` chord stems for MusicKey using FluidSynth + FFmpeg.

Outputs:
  assets/audio/{genre}/track_{1..4}_{chord}.ogg   (4 genres x 14 chords x 4 tracks = 224 files)
Also ensures all 4 asset directories are registered in pubspec.yaml.
"""

from __future__ import annotations

import os
import re
import shutil
import struct
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SF2_PATH = ROOT / "assets" / "sf2" / "TimGM6mb.sf2"
AUDIO_DIR = ROOT / "assets" / "audio"
PUBSPEC_PATH = ROOT / "pubspec.yaml"

TPQ = 480
BAR_TICKS = TPQ * 4  # 1 bar (4 beats) @ 120 BPM = 2.00 seconds
TEMPO_US = 500_000   # 120 BPM
STEM_SECONDS = 2.0

CHORD_ROOTS = {
    "A": 57, "B": 59, "C": 60, "D": 62, "E": 64, "F": 65, "G": 67,
}
CHORDS: list[tuple[str, int, bool]] = [
    *[(name, midi, False) for name, midi in CHORD_ROOTS.items()],
    *[(f"{name}m", midi, True) for name, midi in CHORD_ROOTS.items()],
]

# Genre definitions: track_1 (perc/drum), track_2 (bass), track_3 (harmony), track_4 (layer)
GENRES: dict[str, dict[str, int | bool]] = {
    "pop": {
        "t1_drum_ch9": True,
        "t2_prog": 33,  # Electric Bass (finger)
        "t3_prog": 0,   # Acoustic Grand Piano
        "t4_prog": 89,  # Warm Pad Synth
    },
    "reggae": {
        "t1_drum_ch9": True,
        "t2_prog": 33,  # Electric Bass (finger)
        "t3_prog": 27,  # Electric Guitar (clean)
        "t4_prog": 18,  # Rock Organ
    },
    "akustik": {
        "t1_drum_ch9": True,
        "t2_prog": 32,  # Acoustic Bass
        "t3_prog": 25,  # Acoustic Guitar (steel)
        "t4_prog": 48,  # String Ensemble 1
    },
    "orchestra": {
        "t1_drum_ch9": False,
        "t1_prog": 47,  # Timpani
        "t2_prog": 42,  # Cello
        "t3_prog": 46,  # Orchestral Harp
        "t4_prog": 48,  # String Ensemble 1
    },
}


def find_bin(name: str, fallback: str | None = None) -> str:
    found = shutil.which(name)
    if found:
        return found
    if fallback and Path(fallback).exists():
        return fallback
    raise FileNotFoundError(f"Required binary not found: {name}")


def _vlq(value: int) -> bytes:
    """Encode unsigned integer as MIDI variable-length quantity."""
    out = [value & 0x7F]
    value >>= 7
    while value:
        out.append((value & 0x7F) | 0x80)
        value >>= 7
    return bytes(reversed(out))


def build_midi(events: list[tuple[int, bytes]]) -> bytes:
    """Build a single-track SMF Format 0 MIDI file from (tick, raw_event) pairs."""
    sorted_events = sorted(events, key=lambda e: e[0])
    track = bytearray()
    # Set tempo to 120 BPM at tick 0.
    track += b"\x00\xFF\x51\x03" + TEMPO_US.to_bytes(3, "big")
    last_tick = 0
    for tick, raw in sorted_events:
        delta = max(0, tick - last_tick)
        track += _vlq(delta) + raw
        last_tick = max(last_tick, tick)
    # Pad end-of-track to exact bar end.
    end_delta = max(0, BAR_TICKS - last_tick)
    track += _vlq(end_delta) + b"\xFF\x2F\x00"

    header = b"MThd" + struct.pack(">IHHH", 6, 0, 1, TPQ)
    return header + b"MTrk" + struct.pack(">I", len(track)) + bytes(track)


def note(events: list[tuple[int, bytes]], ch: int, pitch: int, start: int, dur: int, vel: int) -> None:
    events.append((start, bytes([0x90 | ch, pitch, vel])))
    events.append((min(BAR_TICKS, start + dur), bytes([0x80 | ch, pitch, 0])))


def prog_change(events: list[tuple[int, bytes]], ch: int, program: int) -> None:
    events.append((0, bytes([0xC0 | ch, program])))


def chord_pitches(root_midi: int, is_minor: bool) -> list[int]:
    third = 3 if is_minor else 4
    return [root_midi, root_midi + third, root_midi + 7]


def build_track_midi(genre: str, track_idx: int, root_midi: int, is_minor: bool) -> bytes:
    cfg = GENRES[genre]
    ev: list[tuple[int, bytes]] = []
    triad = chord_pitches(root_midi, is_minor)

    if track_idx == 1:
        if cfg.get("t1_drum_ch9"):
            ch = 9
            if genre == "pop":
                for b in (0, 2):
                    note(ev, ch, 36, b * TPQ, 120, 105)  # Kick
                for b in (1, 3):
                    note(ev, ch, 38, b * TPQ, 120, 95)   # Snare
                for step in range(8):
                    note(ev, ch, 42, step * (TPQ // 2), 60, 72)  # Hi-hat
            elif genre == "reggae":
                note(ev, ch, 36, 2 * TPQ, 140, 108)  # One-drop kick on beat 3
                note(ev, ch, 37, 2 * TPQ, 100, 92)   # Rimshot
                for step in range(8):
                    note(ev, ch, 42, step * (TPQ // 2), 60, 62 if step % 2 == 0 else 78)
            else:  # akustik (percussion / cajon feel)
                note(ev, ch, 36, 0, 120, 96)
                note(ev, ch, 36, int(1.5 * TPQ), 120, 82)
                note(ev, ch, 38, 1 * TPQ, 100, 78)
                note(ev, ch, 38, 3 * TPQ, 100, 78)
                for step in range(8):
                    note(ev, ch, 70, step * (TPQ // 2), 60, 56)  # Maracas/shaker
        else:  # orchestra timpani
            ch = 0
            prog_change(ev, ch, int(cfg["t1_prog"]))
            note(ev, ch, root_midi - 12, 0, TPQ, 96)
            note(ev, ch, root_midi - 17, 2 * TPQ, TPQ, 84)

    elif track_idx == 2:
        ch = 0
        prog_change(ev, ch, int(cfg["t2_prog"]))
        bass_root = root_midi - 12
        bass_fifth = bass_root - 5
        if genre == "pop":
            for b in range(4):
                note(ev, ch, bass_root if b < 3 else bass_fifth, b * TPQ, TPQ - 40, 92)
        elif genre == "reggae":
            note(ev, ch, bass_root, 0, int(0.75 * TPQ), 100)
            note(ev, ch, bass_root, TPQ, int(0.75 * TPQ), 92)
            note(ev, ch, bass_fifth, 2 * TPQ, int(0.75 * TPQ), 96)
            note(ev, ch, bass_root, 3 * TPQ, int(0.75 * TPQ), 88)
        elif genre == "akustik":
            note(ev, ch, bass_root, 0, int(1.5 * TPQ), 88)
            note(ev, ch, bass_fifth, 2 * TPQ, int(1.5 * TPQ), 82)
        else:  # orchestra cello & bass sustained
            note(ev, ch, bass_root, 0, BAR_TICKS - 20, 86)

    elif track_idx == 3:
        ch = 0
        prog_change(ev, ch, int(cfg["t3_prog"]))
        if genre == "pop":
            for b in (0, 2):
                for p in triad:
                    note(ev, ch, p, b * TPQ, int(1.85 * TPQ), 80)
        elif genre == "reggae":
            # Classic off-beat skank on "and" of 1, 2, 3, 4.
            for b in range(4):
                start = b * TPQ + TPQ // 2
                for p in triad:
                    note(ev, ch, p + 12, start, 150, 88)
        elif genre == "akustik":
            # Gentle strummed arpeggio feel.
            for b in range(4):
                for idx, p in enumerate(triad):
                    note(ev, ch, p, b * TPQ + idx * 24, TPQ - 30, 74 - idx * 4)
        else:  # orchestra harp arpeggio
            arp = [triad[0], triad[1], triad[2], triad[0] + 12]
            for step in range(8):
                note(ev, ch, arp[step % len(arp)], step * (TPQ // 2), TPQ, 74)

    else:  # track_idx == 4
        ch = 0
        prog_change(ev, ch, int(cfg["t4_prog"]))
        if genre == "reggae":
            # Organ bubble/chop.
            for b in range(4):
                for p in triad:
                    note(ev, ch, p, b * TPQ + TPQ // 2, 180, 68)
        else:
            # Sustained pad / strings across full bar for seamless loop.
            for p in triad:
                note(ev, ch, p + (12 if genre == "orchestra" else 0), 0, BAR_TICKS - 10, 66)

    return build_midi(ev)


def render_one(
    fluidsynth: str,
    ffmpeg: str,
    tmp_dir: Path,
    genre: str,
    chord_name: str,
    root_midi: int,
    is_minor: bool,
    track_idx: int,
) -> Path:
    out_ogg = AUDIO_DIR / genre / f"track_{track_idx}_{chord_name}.ogg"
    out_ogg.parent.mkdir(parents=True, exist_ok=True)
    stem_id = f"{genre}_t{track_idx}_{chord_name}"
    mid_path = tmp_dir / f"{stem_id}.mid"
    wav_path = tmp_dir / f"{stem_id}.wav"

    mid_path.write_bytes(build_track_midi(genre, track_idx, root_midi, is_minor))

    subprocess.run(
        [
            fluidsynth,
            "-ni",
            "-g", "0.85",
            "-F", str(wav_path),
            "-r", "44100",
            str(SF2_PATH),
            str(mid_path),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    subprocess.run(
        [
            ffmpeg,
            "-y",
            "-i", str(wav_path),
            "-t", f"{STEM_SECONDS:.2f}",
            "-c:a", "libvorbis",
            "-q:a", "3",
            str(out_ogg),
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )

    mid_path.unlink(missing_ok=True)
    wav_path.unlink(missing_ok=True)
    return out_ogg


def register_assets_in_pubspec() -> None:
    text = PUBSPEC_PATH.read_text(encoding="utf-8")
    asset_lines = [f"    - assets/audio/{genre}/" for genre in GENRES]

    if all(line in text for line in asset_lines):
        print("pubspec.yaml already lists all 4 asset directories.")
        return

    # Replace commented assets block if present, otherwise append under `flutter:`.
    commented_block = re.compile(
        r"(\nflutter:\s*\n(?:.*\n)*?)(\s*# To add assets to your application.*\n(?:\s*#.*\n)*)",
    )
    asset_section = "  assets:\n" + "\n".join(asset_lines) + "\n"

    if re.search(r"^\s{2}assets:\s*$", text, flags=re.MULTILINE):
        missing = [line for line in asset_lines if line not in text]
        text = re.sub(
            r"(^\s{2}assets:\s*\n)",
            r"\1" + "\n".join(missing) + "\n",
            text,
            count=1,
            flags=re.MULTILINE,
        )
    elif commented_block.search(text):
        text = commented_block.sub(lambda m: m.group(1) + asset_section, text, count=1)
    else:
        text = text.rstrip() + "\n" + asset_section

    PUBSPEC_PATH.write_text(text, encoding="utf-8")
    print("Registered 4 audio asset directories in pubspec.yaml.")


def main() -> None:
    if not SF2_PATH.exists():
        raise FileNotFoundError(
            f"SoundFont missing at {SF2_PATH}. Download TimGM6mb.sf2 into assets/sf2/ first."
        )

    fluidsynth = find_bin("fluidsynth", r"C:\tools\fluidsynth\bin\fluidsynth.exe")
    ffmpeg = find_bin("ffmpeg")
    print(f"Using FluidSynth: {fluidsynth}")
    print(f"Using FFmpeg:     {ffmpeg}")
    print(f"Using SoundFont:  {SF2_PATH}")

    jobs = [
        (genre, name, midi, is_minor, track_idx)
        for genre in GENRES
        for name, midi, is_minor in CHORDS
        for track_idx in (1, 2, 3, 4)
    ]

    total = len(jobs)
    done = 0
    with tempfile.TemporaryDirectory(prefix="musickey_render_") as tmp:
        tmp_dir = Path(tmp)
        with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 2)) as pool:
            futures = [
                pool.submit(render_one, fluidsynth, ffmpeg, tmp_dir, *job)
                for job in jobs
            ]
            for fut in as_completed(futures):
                fut.result()
                done += 1
                if done % 28 == 0 or done == total:
                    print(f"Rendered {done}/{total} stems...")

    register_assets_in_pubspec()
    print("Done! All multi-genre .ogg assets generated.")


if __name__ == "__main__":
    main()
