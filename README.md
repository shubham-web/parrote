<p align="center">
  <img src="Parrote/Resources/Assets.xcassets/AppIcon.appiconset/icon_256.png" width="128" height="128" alt="Parrote icon">
</p>

<h1 align="center">Parrote</h1>

<p align="center">
  <strong>Speak naturally, type perfectly.</strong><br>
  A native macOS push-to-talk dictation app — hold a key, speak, and your words are transcribed, cleaned up, and pasted into any app. All running locally on your Mac.
</p>

<p align="center">
  <a href="https://github.com/shubham-web/parrote/releases/latest">Download</a> &bull;
  <a href="https://parrote.shubhamp.dev">Website</a> &bull;
  <a href="#installation">Install</a> &bull;
  <a href="#building-from-source">Build</a>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-blue?style=flat-square" alt="macOS 14.0+">
  <img src="https://img.shields.io/badge/license-MIT-green?style=flat-square" alt="MIT License">
  <img src="https://img.shields.io/github/v/release/shubham-web/parrote?style=flat-square&color=orange" alt="Latest Release">
</p>

---

## How It Works

1. **Hold your trigger key** (default: Right Option) and speak
2. **WhisperKit** transcribes your speech on-device
3. **Ollama** *(optional)* improves the text based on the active dictation mode (Normal, Message, Email, or Instructions)
4. The result is **pasted** into whatever app you're using

Everything runs locally. No cloud services, no subscriptions, no data leaves your Mac.

> Parrote works without Ollama — you'll get raw Whisper transcriptions. Install Ollama to get polished output.

## Features

- **Push-to-talk** — hold a key to record, release to transcribe
- **100% local** — WhisperKit for STT, Ollama for text cleanup, nothing leaves your machine
- **Works everywhere** — result is pasted into any app via clipboard
- **Dictation modes** — Normal, Message, Email, and Instructions/Prompt — each tailored for different writing contexts
- **Auto-detect mode** — automatically picks the right mode based on the active app (e.g. Slack -> Message, Mail -> Email)
- **Voice prefix switching** — say "email:" or "message:" at the start of your dictation to override the mode on the fly
- **Menu bar app** — lives in your menu bar, out of the way
- **Customizable hotkey** — Right Option, Caps Lock, Fn, or any key you prefer
- **Inline mode picker** — switch modes directly from the recording nudge panel
- **Copy-only mode** — option to copy to clipboard without auto-pasting
- **Language selection** — choose your transcription language in settings
- **Dictation history** — searchable history with copy, re-process, and audio playback
- **Microphone selection** — pick any input device from the menu bar
- **Optional LLM cleanup** — Ollama improves transcriptions; works without it too
- **Recording indicator** — floating panel shows recording state with waveform visualization
- **Tabbed settings** — organized settings across General, LLM, Modes, and About tabs
- **Auto-update checking** — checks GitHub for new releases so you never miss an update

## Requirements

- macOS 14.0 (Sonoma) or later
- ~1.5 GB disk space for the Whisper model (downloaded on first launch)
- *(Optional)* [Ollama](https://ollama.com) — for LLM-powered text improvement

## Installation

### 1. Download Parrote

Download `Parrote.zip` from the [latest release](https://github.com/shubham-web/parrote/releases/latest), unzip, and drag to `/Applications`.

### 2. Open the app (unsigned app workaround)

Since Parrote is not notarized, macOS will block it on first launch. To open it:

1. **Right-click** (or Control-click) `Parrote.app` and select **Open**
2. Click **Open** in the dialog that appears
3. Alternatively, run in Terminal:
   ```bash
   xattr -cr /Applications/Parrote.app
   ```

You only need to do this once.

### 3. Grant Permissions

The onboarding flow will guide you through granting:
- **Accessibility** — needed for global hotkey detection
- **Microphone** — needed for recording your voice

### 4. *(Optional)* Install Ollama for smarter output

Parrote works out of the box with raw Whisper transcriptions. For cleaner results (better grammar, punctuation, formatting), install [Ollama](https://ollama.com) and pull a model:

```bash
ollama serve
ollama pull gemma3:12b
```

You can toggle this on/off in **Settings > LLM > "Skip text processing"**.

## Usage

| Action | Default Key |
|---|---|
| Hold to record, release to stop | **Right Option** |
| Press to start, press to stop | **Caps Lock** (if configured) |

- Look for the **waveform icon** in the menu bar
- Open **Parrote Home** from the menu bar for settings, stats, and history
- Parrote auto-detects the best dictation mode for the active app, or you can pick one from the nudge panel while recording
- Say "email:" or "message:" at the start to override the mode with your voice
- Configure your trigger key, language, LLM model, and modes in settings
- Select your preferred microphone from the menu bar

## Building from Source

Requires **Xcode 16+** and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
# Install XcodeGen
brew install xcodegen

# Clone and generate project
git clone https://github.com/shubham-web/parrote.git
cd parrote
xcodegen generate

# Build
xcodebuild -project Parrote.xcodeproj -scheme Parrote -configuration Debug build \
  -derivedDataPath /tmp/ParroteDerivedData \
  BUILD_DIR=/tmp/ParroteDerivedData/Build/Products

# The built app is at:
# /tmp/ParroteDerivedData/Build/Products/Debug/Parrote.app
```

## Tech Stack

| Component | Technology |
|---|---|
| UI | SwiftUI + AppKit hybrid |
| Global Hotkeys | CGEventTap |
| Audio Recording | AVAudioEngine |
| Speech-to-Text | [WhisperKit](https://github.com/argmaxinc/WhisperKit) (on-device) |
| Text Cleanup | [Ollama](https://ollama.com) (local LLM) |
| Persistence | JSON + FileManager |

## Contributing

Contributions are welcome! Feel free to open issues and pull requests.

1. Fork the repository
2. Create your feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes
4. Push to the branch
5. Open a Pull Request

## License

[MIT](LICENSE) &copy; 2026 Shubham
