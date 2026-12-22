<div align="center">

<img src="assets/images/logo.png" alt="BANDPAD" width="108" />

# BANDPAD

**Live Chord & Multi-Genre Music Pad**

Play full-band Major and Minor chords in real time on **Android**, **Windows**, and **Web**.  
Built with **Flutter** and **`flutter_soloud`**.

![Version](https://img.shields.io/badge/version-0.0.1--beta-FFD54F?style=flat-square&labelColor=1A1A1A)
![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?style=flat-square&logo=flutter&logoColor=white)
![Platforms](https://img.shields.io/badge/Android%20%7C%20Windows%20%7C%20Web-FFA000?style=flat-square&labelColor=1A1A1A)

</div>

---

## Preview

| Loading | Pad & Mixer |
| :---: | :---: |
| ![Loading](docs/screenshot_splash.png) | ![Main Pad](docs/screenshot_main.png) |

---

## Features

- **14 Chord Pads** — Major (`A–G`) on the top row, Minor (`Am–Gm`) on the bottom row, locked in landscape layout.
- **4-Track Synchronized Playback** — Preloaded `.ogg` stems played together from RAM via `flutter_soloud` for low-latency response.
- **Smooth Chord Transitions** — Switching chords mid-bar keeps the beat position locked with crossfading (`80 ms` in / `250 ms` out) and light room reverb.
- **Live Instrument Mixer** — Independent mute and volume sliders for each instrument; labels switch automatically with the selected genre.
- **Loop & Sustain Mode** — Held pads loop continuously. Toggle Sustain with `Space` to latch a chord until another chord is pressed or stopped.
- **Transpose, Octave & Tempo** — Shift pitch from `-12` to `+12` semitones, jump octaves (`-8va` / `+8va`), and adjust tempo between `60–180 BPM`.
- **Responsive Input** — Multi-touch pointer tracking on mobile (no stuck notes) and repeat-event filtering on desktop keyboards.
- **Instant Stop / Panic** — Hit `Esc` to cut all sound immediately.

---

## Keyboard Mapping

### Major Chords

| Key | Chord |
| :---: | :--- |
| `1` | A |
| `2` | B |
| `3` | C |
| `4` | D |
| `5` | E |
| `6` | F |
| `7` | G |

### Minor Chords

| Key | Chord |
| :---: | :--- |
| `Q` | Am |
| `W` | Bm |
| `E` | Cm |
| `R` | Dm |
| `T` | Em |
| `Y` | Fm |
| `U` | Gm |

### Controls

| Key | Action |
| :---: | :--- |
| `Space` | Toggle Sustain / Hold |
| `Esc` | Stop All (Panic) |
| `-` | Transpose `-1` semitone |
| `+` | Transpose `+1` semitone |

---

## Genres

| Genre | Instruments |
| :--- | :--- |
| **Pop** | Drum, Bass, Piano, Synth |
| **Reggae** | Drum, Bass, Guitar, Organ |
| **Acoustic** | Cajon / Percussion, Acoustic Bass, Acoustic Guitar, Strings |
| **Orchestra** | Timpani / Percussion, Cello & Bass, Piano / Harp, Strings |

---

## Getting Started

```powershell
git clone https://github.com/ferdyas/BANDPAD.git
cd BANDPAD
flutter pub get
```

Run:

```powershell
flutter run -d chrome      # Web
flutter run -d windows     # Windows Desktop (requires Developer Mode)
flutter run                # Android device or emulator
```

Build:

```powershell
flutter build windows
flutter build apk
```

### Audio Assets

Pre-rendered `.ogg` stems (224 files, `5.75 MB` total) live under `assets/audio/`. To rebuild them after editing patterns (requires Python 3, FluidSynth, and FFmpeg):

```powershell
python scripts/generate_audio_assets.py
```

---

## Project Structure

```text
BANDPAD/
├── assets/
│   ├── audio/
│   │   ├── pop/
│   │   ├── reggae/
│   │   ├── akustik/
│   │   └── orchestra/
│   ├── images/
│   │   └── logo.png
│   └── sf2/
│       └── TimGM6mb.sf2
├── docs/
│   ├── screenshot_splash.png
│   └── screenshot_main.png
├── lib/
│   ├── models/
│   │   ├── chord.dart
│   │   └── genre.dart
│   ├── screens/
│   │   └── splash_screen.dart
│   ├── services/
│   │   └── audio_controller.dart
│   ├── widgets/
│   │   ├── chord_pad.dart
│   │   ├── gold_grid_background.dart
│   │   └── mixer_panel.dart
│   └── main.dart
├── scripts/
│   └── generate_audio_assets.py
├── test/
│   └── widget_test.dart
└── pubspec.yaml
```

---

## License

© 2026 **@yacchan**. All rights reserved.
