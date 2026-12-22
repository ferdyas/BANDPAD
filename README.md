# BANDPAD

> **Live Chord & Multi-Genre Music Pad** — Aplikasi instrumen chord pad interaktif lintas platform (Android, Windows Desktop, dan Web) dibangun dengan **Flutter** & **`flutter_soloud`**.

<p align="center">
  <img src="assets/images/logo.png" alt="BANDPAD Logo" width="120" />
</p>

## Preview

| Loading Screen (Landscape) | Halaman Utama & Mixer |
| :---: | :---: |
| ![BANDPAD Splash Screen](docs/screenshot_splash.png) | ![BANDPAD Main Pad](docs/screenshot_main.png) |

---

## Fitur Utama

- **14 Chord Pad Instan** — Baris atas **Mayor** (`A–G`) dan baris bawah **Minor** (`Am–Gm`), dikunci **landscape** agar nyaman dimainkan di HP maupun Desktop.
- **Audio Multi-Track Sinkron (`flutter_soloud`)** — Setiap chord memutar **4 stem audio** (`.ogg`) secara bersamaan dan di-preload ke RAM saat genre dipilih.
- **Groove-Locked Crossfade + Reverb Halus** — Pindah chord di tengah bar tetap menjaga posisi ketukan (`seek`), dipadukan crossfade (`fadeIn 80 ms` / `fadeOut 250 ms`) dan *freeverb* ringan agar transisi mengalir halus.
- **Multi-Genre & Mixer Dinamis** — 4 genre bawaan (`Pop`, `Reggae`, `Akustik`, `Orchestra`) dengan label instrumen otomatis menyesuaikan genre, lengkap dengan **Mute/Unmute** dan **Volume Slider** per instrumen.
- **Always-Loop & Sustain Mode (`Space`)** — Nada terus ber-loop selama tombol/pad ditahan; pada Sustain ON, nada tetap berjalan sampai diganti chord baru (*monophonic replace*) atau dihentikan.
- **Stop All / Panic (`Esc`)** — Memutus seluruh audio seketika.
- **Transpose & Octave (`-` / `+`, `-8va` / `+8va`)** — Geser nada dasar dari `-12` hingga `+12` semitone.
- **BPM / Tempo Control** — Slider & tombol `60–180 BPM`.
- **Input Anti-Bug** —
  - **Desktop:** `KeyboardListener` mengabaikan `KeyRepeatEvent` agar nada tidak gagap saat ditahan.
  - **Android (Multi-touch):** Menggunakan `Listener` (`onPointerDown`, `onPointerUp`, `onPointerCancel`) untuk melacak tiap `pointerId` secara independen agar bebas *stuck note*.
- **Branded Splash Screen** — Tema Hitam–Kuning Emas (`#0D0D0D`, `#FFD54F → #FFA000`), progress bar terhubung langsung ke proses preload `flutter_soloud` dengan jeda minimum `3 detik`.

---

## Key Mapping (Desktop)

| Tombol | Fungsi |
| :--- | :--- |
| `1` `2` `3` `4` `5` `6` `7` | Chord **Mayor**: `A` `B` `C` `D` `E` `F` `G` |
| `Q` `W` `E` `R` `T` `Y` `U` | Chord **Minor**: `Am` `Bm` `Cm` `Dm` `Em` `Fm` `Gm` |
| `Space` | Toggle **Sustain / Hold Mode** |
| `Esc` | **Stop All / Panic Button** |
| `-` / `+` | **Transpose** `-1` / `+1` semitone |

---

## Multi-Genre & Label Mixer Dinamis

| Track Internal | Pop | Reggae | Akustik | Orchestra |
| :--- | :--- | :--- | :--- | :--- |
| `track_1` | Drum | Drum | Kajon / Perkusi | Timpani / Perkusi |
| `track_2` | Bass | Bass | Bass Akustik | Cello & Bass |
| `track_3` | Piano | Gitar | Gitar Akustik | Piano / Harp |
| `track_4` | Synth | Organ | Biola / Strings | Strings (Biola) |

---

## Cara Menjalankan

Pastikan **Flutter SDK** sudah terpasang (`flutter doctor`), lalu jalankan dari root proyek:

```powershell
flutter pub get

# Tes cepat di browser
flutter run -d chrome

# Aplikasi Desktop Windows (aktifkan Windows Developer Mode jika diminta)
flutter run -d windows

# Perangkat Android / Emulator
flutter run
```

### Build Rilis

```powershell
flutter build windows   # Output: build/windows/x64/runner/Release/
flutter build apk       # Output: build/app/outputs/flutter-apk/app-release.apk
```

---

## Generate Ulang Aset Audio (`.ogg`)

Proyek menyertakan **224 stem audio `.ogg`** (`4 genre × 14 chord × 4 track`, total `5.75 MB`) di `assets/audio/`. Untuk merender ulang atau memodifikasi pola ritme (membutuhkan **Python 3**, **FluidSynth**, dan **FFmpeg**):

```powershell
python scripts/generate_audio_assets.py
```

SoundFont referensi disimpan di `assets/sf2/TimGM6mb.sf2` (tidak ikut di-bundle ke APK/EXE agar ukuran aplikasi tetap ringan).

---

## Struktur Proyek

```text
BANDPAD/
├── assets/
│   ├── images/logo.png          # Logo & sumber app icon
│   ├── sf2/TimGM6mb.sf2         # SoundFont untuk render stem
│   └── audio/                   # 224 file stem .ogg (pop, reggae, akustik, orchestra)
├── docs/                        # Screenshot dokumentasi README
├── lib/
│   ├── main.dart                # Entry point, orientation lock, ChordPadScreen
│   ├── models/                  # Definisi chord & genre
│   ├── screens/splash_screen.dart
│   ├── services/audio_controller.dart
│   └── widgets/                 # ChordPad, MixerPanel, GoldGridBackground
├── scripts/
│   └── generate_audio_assets.py
└── test/
    └── widget_test.dart
```

---

## Lisensi & Copyright

© 2026 **@yacchan**. All rights reserved.
