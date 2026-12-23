#!/usr/bin/env python3
"""Generate 6-track multi-genre `.ogg` chord stems for MusicKey using FluidSynth + FFmpeg.

Outputs:
  assets/audio/{genre}/track_{1..6}_{chord}.ogg   (4 genres x 14 chords x 6 tracks = 336 files)
Also ensures all 4 asset directories are registered in pubspec.yaml.
"""

from __future__ import annotations

import argparse
import math
import os
import random
import re
import shutil
import struct
import subprocess
import tempfile
import wave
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

# Genre definitions: track_1..6
GENRES: dict[str, dict[str, int | bool]] = {
    "pop": {
        "t1_drum_ch9": True,
        "t2_prog": 33,  # Electric Bass (finger)
        "t3_prog": 0,   # Acoustic Grand Piano
        "t4_prog": 89,  # Warm Pad Synth
        "t5_prog": 27,  # Electric Guitar (clean)
        "t6_prog": 61,  # Brass Section
    },
    "reggae": {
        "t1_drum_ch9": True,
        "t2_prog": 33,  # Electric Bass (finger)
        "t3_prog": 27,  # Electric Guitar (clean)
        "t4_prog": 18,  # Rock Organ
        "t5_prog": 61,  # Horns / Brass
        "t6_drum_ch9": True,  # Conga / Bongo percussion
    },
    "akustik": {
        "t1_drum_ch9": True,
        "t2_prog": 32,  # Acoustic Bass
        "t3_prog": 25,  # Acoustic Guitar (steel)
        "t4_prog": 48,  # String Ensemble 1
        "t5_prog": 0,   # Acoustic Grand Piano
        "t6_prog": 73,  # Flute
    },
    "orchestra": {
        "t1_drum_ch9": False,
        "t1_prog": 47,  # Timpani
        "t2_prog": 42,  # Cello
        "t3_prog": 46,  # Orchestral Harp
        "t4_prog": 48,  # String Ensemble 1
        "t5_prog": 60,  # French Horn
        "t6_prog": 73,  # Flute / Woodwinds
    },
}


def find_bin(name: str, fallbacks: list[str] | None = None) -> str:
    found = shutil.which(name)
    if found:
        return found
    for fb in fallbacks or []:
        if Path(fb).exists():
            return fb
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

    elif track_idx == 4:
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

    elif track_idx == 5:
        ch = 0
        prog_change(ev, ch, int(cfg["t5_prog"]))
        if genre == "pop":
            # Syncopated clean electric guitar strum.
            for start in (0, int(1.5 * TPQ), 2 * TPQ, int(3.5 * TPQ)):
                for p in triad:
                    note(ev, ch, p + 12, start, 200, 76)
        elif genre == "reggae":
            # Horns/brass off-beat stab.
            for b in (1, 3):
                for p in triad:
                    note(ev, ch, p + 12, b * TPQ + TPQ // 2, 180, 82)
        elif genre == "akustik":
            # Gentle acoustic piano chords on beats 1 & 3.
            for b in (0, 2):
                for p in triad:
                    note(ev, ch, p, b * TPQ, int(1.8 * TPQ), 72)
        else:  # orchestra French Horn sustained fifth/root
            note(ev, ch, triad[0], 0, BAR_TICKS - 20, 74)
            note(ev, ch, triad[2], 0, BAR_TICKS - 20, 68)

    else:  # track_idx == 6
        if genre == "reggae" and cfg.get("t6_drum_ch9"):
            # Conga & Bongo percussion groove on GM channel 9.
            ch = 9
            for step, pitch, vel in (
                (0, 63, 82),    # Open Hi Conga
                (1, 62, 68),    # Mute Hi Conga
                (2, 64, 78),    # Low Conga
                (3, 60, 74),    # Hi Bongo
                (4, 63, 84),
                (5, 61, 70),    # Low Bongo
                (6, 64, 80),
                (7, 62, 72),
            ):
                note(ev, ch, pitch, step * (TPQ // 2), 120, vel)
        else:
            ch = 0
            prog_change(ev, ch, int(cfg["t6_prog"]))
            if genre == "pop":
                # Brass punch on beat 1 and "and" of 4.
                for p in triad:
                    note(ev, ch, p + 12, 0, TPQ // 2, 82)
                    note(ev, ch, p + 12, int(3.5 * TPQ), TPQ // 2 - 10, 76)
            else:
                # Akustik / Orchestra Flute melodic arpeggio.
                mel = [triad[2] + 12, triad[1] + 12, triad[0] + 12, triad[1] + 12]
                for b, p in enumerate(mel):
                    note(ev, ch, p, b * TPQ, TPQ - 30, 72)

    return build_midi(ev)


def _midi_to_hz(midi: int) -> float:
    return 440.0 * (2.0 ** ((midi - 69) / 12.0))


def render_synth_wav(
    wav_path: Path,
    genre: str,
    root_midi: int,
    is_minor: bool,
    track_idx: int,
) -> None:
    """Pure-Python fallback synthesizer when FluidSynth is not installed."""
    sr = 44100
    n_samples = int(sr * STEM_SECONDS)
    buf = [0.0] * n_samples
    triad = chord_pitches(root_midi, is_minor)

    def add_tone(freq: float, start_s: float, dur_s: float, amp: float,
                 harmonics: tuple[tuple[float, float], ...], decay: float = 4.5) -> None:
        i0 = max(0, int(start_s * sr))
        i1 = min(n_samples, int((start_s + dur_s) * sr))
        for i in range(i0, i1):
            t = (i - i0) / sr
            attack = min(1.0, t / 0.012)
            release = min(1.0, (i1 - i) / (0.025 * sr))
            env = attack * release * math.exp(-decay * t)
            val = 0.0
            for mult, weight in harmonics:
                val += weight * math.sin(2.0 * math.pi * freq * mult * t)
            buf[i] += amp * env * val

    def add_conga(freq: float, start_s: float, amp: float) -> None:
        i0 = max(0, int(start_s * sr))
        i1 = min(n_samples, int((start_s + 0.18) * sr))
        rng = random.Random(int(start_s * 1000))
        for i in range(i0, i1):
            t = (i - i0) / sr
            f = freq * (1.0 + 0.35 * math.exp(-35.0 * t))
            env = math.exp(-18.0 * t)
            noise = (rng.random() * 2.0 - 1.0) * 0.15 * math.exp(-55.0 * t)
            buf[i] += amp * (env * math.sin(2.0 * math.pi * f * t) + noise)

    if track_idx == 5:
        if genre == "pop":
            harm = ((1.0, 0.7), (2.0, 0.25), (3.0, 0.12))
            for st in (0.0, 0.75, 1.0, 1.75):
                for p in triad:
                    add_tone(_midi_to_hz(p + 12), st, 0.25, 0.14, harm, decay=7.0)
        elif genre == "reggae":
            harm = ((1.0, 0.6), (2.0, 0.35), (3.0, 0.25), (4.0, 0.12))
            for st in (0.75, 1.75):
                for p in triad:
                    add_tone(_midi_to_hz(p + 12), st, 0.22, 0.15, harm, decay=5.0)
        elif genre == "akustik":
            harm = ((1.0, 0.75), (2.0, 0.22), (3.0, 0.08))
            for st in (0.0, 1.0):
                for p in triad:
                    add_tone(_midi_to_hz(p), st, 0.90, 0.14, harm, decay=3.0)
        else:  # orchestra French Horn
            harm = ((1.0, 0.65), (2.0, 0.3), (3.0, 0.15))
            add_tone(_midi_to_hz(triad[0]), 0.0, 1.95, 0.18, harm, decay=0.7)
            add_tone(_midi_to_hz(triad[2]), 0.0, 1.95, 0.14, harm, decay=0.7)
    else:  # track_idx == 6
        if genre == "reggae":
            hits = (
                (0.0, 320.0, 0.34), (0.25, 290.0, 0.24),
                (0.5, 210.0, 0.32), (0.75, 420.0, 0.28),
                (1.0, 320.0, 0.35), (1.25, 360.0, 0.24),
                (1.5, 210.0, 0.32), (1.75, 290.0, 0.26),
            )
            for st, freq, amp in hits:
                add_conga(freq, st, amp)
        elif genre == "pop":
            harm = ((1.0, 0.55), (2.0, 0.35), (3.0, 0.25), (4.0, 0.15))
            for st in (0.0, 1.75):
                for p in triad:
                    add_tone(_midi_to_hz(p + 12), st, 0.24, 0.14, harm, decay=4.5)
        else:  # akustik / orchestra Flute
            harm = ((1.0, 0.85), (2.0, 0.12), (3.0, 0.04))
            mel = [triad[2] + 12, triad[1] + 12, triad[0] + 12, triad[1] + 12]
            for b, p in enumerate(mel):
                add_tone(_midi_to_hz(p), b * 0.5, 0.46, 0.18, harm, decay=1.8)

    pcm = bytearray()
    for sample in buf:
        clamped = max(-0.95, min(0.95, sample))
        pcm += struct.pack("<h", int(clamped * 32767))
    with wave.open(str(wav_path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(bytes(pcm))


def render_one(
    fluidsynth: str | None,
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

    if fluidsynth:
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
    else:
        render_synth_wav(wav_path, genre, root_midi, is_minor, track_idx)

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
    parser = argparse.ArgumentParser(description="Generate BANDPAD .ogg audio stems.")
    parser.add_argument(
        "--only-missing",
        action="store_true",
        help="Only generate .ogg files that do not already exist.",
    )
    args = parser.parse_args()

    fluidsynth: str | None = None
    try:
        fluidsynth = find_bin("fluidsynth", [r"C:\tools\fluidsynth\bin\fluidsynth.exe"])
    except FileNotFoundError:
        fluidsynth = None

    if fluidsynth and not SF2_PATH.exists():
        raise FileNotFoundError(
            f"SoundFont missing at {SF2_PATH}. Download TimGM6mb.sf2 into assets/sf2/ first."
        )

    ffmpeg = find_bin(
        "ffmpeg",
        [r"C:\mpv\ffmpeg.exe", r"C:\Program Files\ShareX\ffmpeg.exe"],
    )
    print(f"Using FluidSynth: {fluidsynth or 'none (pure-Python synth fallback)'}")
    print(f"Using FFmpeg:     {ffmpeg}")
    if fluidsynth:
        print(f"Using SoundFont:  {SF2_PATH}")

    only_missing = args.only_missing or (fluidsynth is None)
    jobs = [
        (genre, name, midi, is_minor, track_idx)
        for genre in GENRES
        for name, midi, is_minor in CHORDS
        for track_idx in (1, 2, 3, 4, 5, 6)
        if not only_missing or not (AUDIO_DIR / genre / f"track_{track_idx}_{name}.ogg").exists()
    ]

    if not jobs:
        print("All 336 audio stems already exist. Nothing to generate.")
        register_assets_in_pubspec()
        return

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
