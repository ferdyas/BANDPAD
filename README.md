<div align="center">

<img src="assets/images/logo.png" alt="BANDPAD Logo" width="110" />

# BANDPAD

**Live Chord & Multi-Genre Music Pad**

Cross-platform interactive chord pad built with **Flutter** and **`flutter_soloud`**.  
Play full-band Major & Minor chords in real time on **Android**, **Windows**, and **Web**.

![Version](https://img.shields.io/badge/version-0.0.1--beta-FFD54F?style=flat-square&labelColor=1A1A1A)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white)
![Platforms](https://img.shields.io/badge/platforms-Android%20%7C%20Windows%20%7C%20Web-FFA000?style=flat-square&labelColor=1A1A1A)

</div>

---

## Preview

| Splash Screen (Landscape) | Chord Pad & Instrument Mixer |
| :---: | :---: |
| ![BANDPAD Splash Screen](docs/screenshot_splash.png) | ![BANDPAD Main Pad](docs/screenshot_main.png) |

---

## Features

- **14 Chord Pads** — Top row **Major** (`A–G`), bottom row **Minor** (`Am–Gm`), locked in **landscape** for both mobile and desktop.
- **Synchronized 4-Track Stems** — Powered by `flutter_soloud`. Each chord triggers 4 preloaded `.ogg` stems simultaneously from RAM with zero disk delay.
- **Groove-Locked Crossfade** — Switching chords mid-bar preserves the current playback position (`seek`) with smooth `80 ms` fade-in, `250 ms` fade-out, and subtle global reverb.
- **Multi-Genre Dynamic Mixer** — Switch between **Pop**, **Reggae**, **Acoustic**, and **Orchestra**; mixer labels update automatically with per-track **Mute** and **Volume** sliders.
- **Always-Loop & Sustain Mode (`Space`)** — Held chords loop continuously until released. In Sustain mode, chords stay latched until replaced by another chord or stopped.
- **Panic / Stop All (`Esc`)** — Cuts all active audio immediately.
- **Transpose, Octave & BPM** — Semitone shift (`-12` to `+12 st`), quick `-8va` / `+8va` buttons, and `60–180 BPM` tempo control.
- **Anti-Bug Input Handling** — Desktop ignores `KeyRepeatEvent` to avoid stutter; touch pads use raw `Listener` pointer IDs for reliable multi-touch with zero stuck notes.
- **Branded Loading Screen** — Black–Gold theme (`#0D0D0D`, `#FFD54F → #FFA000`) with a progress bar wired directly to audio preloading (minimum `3 s`).

---

## Keyboard Mapping

| Key | Action |
| :--- | :--- |
| `1` – `7` | **Major Chords**: `A`, `B`, `C`, `D`, `E`, `F`, `G` |
| `Q` – `U` | **Minor Chords**: `Am`, `Bm`, `Cm`, `Dm`, `Em`, `Fm`, `Gm` |
| `Space` | Toggle **Sustain / Hold Mode** |
| `Esc` | **Stop All / Panic** |
| `-` / `+` | **Transpose** `-1` / `+1` semitone |

---

## Multi-Genre Mixer

| Track | Pop | Reggae | Akustik | Orchestra |
| :--- | :--- | :--- | :--- | :--- |
| `track_1` | Drum | Drum | Kajon / Perkusi | Timpani / Perkusi |
| `track_2` | Bass | Bass | Bass Akustik | Cello & Bass |
| `track_3` | Piano | Gitar | Gitar Akustik | Piano / Harp |
| `track_4` | Synth | Organ | Biola / Strings | Strings (Biola) |

---

## Getting Started

### Run Locally

```powershell
flutter pub get

# Web (quick preview)
flutter run -d chrome

# Windows Desktop (requires Developer Mode enabled)
flutter run -d windows

# Android device or emulator
flutter run
```

### Build Releases

```powershell
flutter build windows   # Output: build/windows/x64/runner/Release/
flutter build apk       # Output: build/app/outputs/flutter-apk/app-release.apk
```

### Regenerate Audio Assets

The repository includes **224 pre-rendered `.ogg` stems** (`4 genres × 14 chords × 4 tracks`, `5.75 MB` total) under `assets/audio/`. To regenerate them (requires **Python 3**, **FluidSynth**, and **FFmpeg**):

```powershell
python scripts/generate_audio_assets.py
```

The reference SoundFont (`assets/sf2/TimGM6mb.sf2`) is kept outside the Flutter asset bundle to keep app builds lightweight.

---

## Project Structure

```text
BANDPAD/
├── assets/
│   ├── images/logo.png
│   ├── sf2/TimGM6mb.sf2
│   └── audio/                    # 224 .ogg stems (pop, reggae, akustik, orchestra)
├── docs/                         # README screenshots
├── lib/
│   ├── main.dart                 # Entry point, orientation lock, ChordPadScreen
│   ├── models/                   # Chord & genre definitions
│   ├── screens/splash_screen.dart
│   ├── services/audio_controller.dart
│   └── widgets/                  # ChordPad, MixerPanel, GoldGridBackground
├── scripts/
│   └── generate_audio_assets.py
└── test/
    └── widget_test.dart
```

---

## Copyright

© 2026 **@yacchan**. All rights reserved.
