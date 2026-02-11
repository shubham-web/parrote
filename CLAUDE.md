# Parrote — Development Guide

## Build & Run

When the user asks to "build" or "zip", produce a distributable `Parrote.zip` in the project root using the steps below.

```bash
# Regenerate Xcode project (required after adding/removing Swift files)
xcodegen generate

# Build (use /tmp DerivedData to avoid stale swift-collections build dir issue)
rm -rf /tmp/ParroteDerivedData
xcodebuild -project Parrote.xcodeproj -scheme Parrote -configuration Debug build \
  -derivedDataPath /tmp/ParroteDerivedData \
  BUILD_DIR=/tmp/ParroteDerivedData/Build/Products

# If Jinja/OrderedCollections fails, remove stale dirs and retry:
# rm -rf /tmp/ParroteDerivedData/SourcePackages/checkouts/swift-collections/build
# then re-run the xcodebuild command above

# Zip for distribution
ditto -c -k --keepParent /tmp/ParroteDerivedData/Build/Products/Debug/Parrote.app Parrote.zip
```

## Architecture

- **SwiftUI + AppKit hybrid** — menu bar app using `MenuBarExtra`, windows via `Window(id:)`, settings via `Settings` scene
- **No App Sandbox** — requires Accessibility (CGEventTap for global hotkeys) and Microphone permissions
- **`LSUIElement: true`** — no dock icon by default; dock icon appears dynamically when windows (settings/onboarding/history) are open
- **Deployment target:** macOS 14.0
- **Project generation:** [XcodeGen](https://github.com/yonaskolb/XcodeGen) via `project.yml`

## Key Patterns

- **`@AppStorage`** wraps UserDefaults for all persisted settings (hotkey config, onboarding state)
- **`@EnvironmentObject`** for shared state: `AppState`, `Orchestrator`, `PermissionsManager`
- **Orchestrator** is the central coordinator: hotkey events → record → transcribe → process → paste
- **Caps Lock** is handled as a toggle (press-to-start/press-to-stop) since macOS doesn't send separate press/release events for it
- **`NSApp.setActivationPolicy(.regular/.accessory)`** toggles dock icon visibility when windows open/close

## Project Structure

```
Parrote/
├── ParroteApp.swift          # @main App, scenes, AppDelegate
├── AppState.swift            # @Published state (phase, model status, etc.)
├── Orchestrator.swift        # Pipeline coordinator
├── Models/
│   └── DictationRecord.swift # History record model + status enum
├── Services/
│   ├── HotkeyService.swift   # Global hotkey via CGEventTap
│   ├── AudioService.swift    # AVAudioEngine recording
│   ├── TranscriptionService.swift  # WhisperKit on-device STT
│   ├── TextProcessingService.swift # Ollama text cleanup
│   ├── PasteService.swift    # Clipboard + simulated Cmd+V
│   └── HistoryService.swift  # JSON persistence + audio file storage
├── UI/                       # All SwiftUI views
│   ├── MenuBarView.swift     # Menu bar popover
│   ├── SettingsView.swift    # Settings window
│   ├── HistoryView.swift     # Full history window
│   ├── NudgePanel*.swift     # Floating recording indicator
│   ├── Onboarding (Setup/Hotkey/MicTest/Dictate/Completion)StepView.swift
│   ├── HotkeyRecorderView.swift  # Key capture widget
│   └── WaveformView.swift    # Audio level visualizer
└── Utilities/
    ├── ParroteError.swift
    └── PermissionsManager.swift
```

## Dependencies

- **[WhisperKit](https://github.com/argmaxinc/WhisperKit)** (SPM, >=0.9.0) — on-device speech-to-text
- **Ollama** (external, user-installed) — local LLM for text cleanup at `http://localhost:11434`

## Common Tasks

- **Adding a new Swift file:** Add the file under `Parrote/`, then run `xcodegen generate`
- **Changing the default hotkey:** Update all `@AppStorage("hotkeyKeyCode")` default values (grep for `kVK_RightOption`)
- **Testing the pipeline:** Use the "Experience it" onboarding step or just trigger the hotkey with Ollama running
