# Parrote Feature Proposals — 2026-02-15

## Executive Summary

Parrote is a solid local-first dictation app with a well-structured Orchestrator pipeline, but it ships with two major gaps: it only supports English despite WhisperKit handling 99 languages, and it hardcodes a single processing mode despite already supporting custom system prompts. The UX has several rough edges around feedback and state visibility that undermine trust during recording. The highest-leverage work is (1) fixing the UX papercuts to make the current experience feel polished, then (2) unlocking multi-language and dictation modes — both of which are 80%+ built and would immediately differentiate Parrote from competitors.

---

## UX Bug Fixes & Quick Wins

Bundle these as a single "polish" work item before any new features. All are small scope, high trust-building impact.

- **Clear All / Delete confirmation dialogs** — prevent accidental data loss
- **Copy confirmation feedback** in menu bar history (brief "Copied" toast or checkmark)
- **"Too short" feedback** — show a message instead of silently discarding short recordings
- **Fix DictateStepView async race condition** — Ollama availability check fires too early
- **Fix dock icon race** when multiple windows open/close simultaneously
- **Extend "Done" nudge duration** to 1.5–2s so users actually see it
- **NudgePanel error state** — show error icon/message on failure instead of perpetual spinner
- **Menu bar icon state** — reflect recording (red dot) and processing (animated) states
- **Position NudgePanel on active screen** (multi-monitor fix)
- **Add skip option** to dictation demo onboarding step
- **Add version number** to Settings view

---

## Feature Proposals

### 1. Multi-Language Support
> Select your dictation language from a dropdown in settings or menu bar.

**Why it matters:** WhisperKit already supports 99 languages. This is the single lowest-effort, highest-reach feature available — it unlocks Parrote for every non-English speaker. Every competitor charges for this or limits language count.

**Scope:** Small

**Key implementation notes:** Change `DecodingOptions.language` from hardcoded `"en"` to a user-selected value. Add `@AppStorage("language")` with a picker in SettingsView and optionally in MenuBarView. WhisperKit provides the language list. Ollama system prompt should mention the selected language for processing.

**Priority:** P0

---

### 2. Dictation Modes / Profiles
> Named presets that swap the LLM system prompt — Clean Transcript, Email, Code Comment, Slack Message, Meeting Notes, Custom.

**Why it matters:** This is Parrote's unique competitive advantage. No other local dictation app lets you reshape output via LLM. Surfacing this as named modes (instead of a raw system prompt text field) makes it accessible to non-technical users. Identified as highest-impact by both the architecture and competitive reviews.

**Scope:** Medium

**Key implementation notes:** `TextProcessingService` already accepts a custom system prompt. Create a `DictationMode` model with name + system prompt + optional icon. Store as JSON via `HistoryService`-style persistence. Add a mode picker to MenuBarView (segmented control or dropdown). Ship 4–5 built-in presets; let users create custom ones in Settings.

**Priority:** P0

---

### 3. Real-Time Transcription Preview
> Show live transcribed text in the NudgePanel while recording.

**Why it matters:** The current experience is a black box — you press the hotkey, see a waveform, and hope it worked. Live text preview builds confidence and lets users catch errors before pasting. Flagged as the biggest UX gap by both competitive and architecture reviews.

**Scope:** Medium

**Key implementation notes:** WhisperKit supports streaming transcription. Pipe interim results from `TranscriptionService` into `AppState` as a `@Published` property. Update `NudgePanelView` to show scrolling text below the waveform. Main risk is latency — buffer interim results and update every ~0.5s.

**Priority:** P1

---

### 4. Copy-Only Mode
> Option to copy transcription to clipboard without auto-pasting via Cmd+V.

**Why it matters:** Auto-paste is the default happy path, but many users want to review before pasting, or paste into apps where simulated Cmd+V doesn't work reliably (terminals, VMs, remote desktop). This was called out in both UX and architecture reviews.

**Scope:** Small

**Key implementation notes:** `PasteService` already copies to clipboard before simulating Cmd+V. Add an `@AppStorage("pasteMode")` toggle (Auto-Paste / Copy Only). Skip the `CGEvent` keystroke simulation when Copy Only is selected. Show "Copied to clipboard" in NudgePanel instead of "Done".

**Priority:** P1

---

### 5. Auto-Stop on Silence
> Automatically stop recording after a configurable period of silence.

**Why it matters:** Removes the friction of remembering to press the hotkey again. Especially valuable for hands-free and accessibility use cases. Convergence point across architecture and competitive reviews.

**Scope:** Small

**Key implementation notes:** `AudioService` already monitors audio levels for the waveform visualization. Add an energy threshold check — if RMS stays below threshold for N seconds (default 2s, configurable), fire the stop callback. Add a toggle + slider in Settings.

**Priority:** P1

---

### 6. Re-Paste from History
> Click any history item to paste it again or copy it to clipboard.

**Why it matters:** Currently history is view-only, which limits its usefulness. Users frequently need to re-use a previous transcription. Quick win that makes the history feature actually functional.

**Scope:** Small

**Key implementation notes:** History items already store the final text. Add a "Paste" button and "Copy" button to each `HistoryRowView`. "Copy" uses `NSPasteboard`; "Paste" calls `PasteService`. MenuBarView already has copy buttons — extend to HistoryView.

**Priority:** P1

---

### 7. App-Aware Context Switching
> Automatically select dictation mode based on the frontmost application.

**Why it matters:** This is the "magic" feature — Parrote detects you're in Mail and uses Email mode, detects Xcode and uses Code mode, detects Slack and uses Slack mode. No competitor does this locally. It compounds the value of Dictation Modes (Proposal #2).

**Scope:** Medium

**Key implementation notes:** Use `NSWorkspace.shared.frontmostApplication?.bundleIdentifier` at recording start. Store a mapping of bundle ID -> dictation mode in Settings. Requires Dictation Modes (#2) to be implemented first. Start with manual mapping; could add auto-detection heuristics later.

**Priority:** P2

---

## Not Now

| Feature | Reason |
|---|---|
| **Voice commands** ("new paragraph", "period") | High complexity, requires NLP layer or keyword detection in the transcription pipeline. Revisit after modes/preview ship. |
| **macOS Shortcuts / App Intents integration** | Good for power users but small audience. Defer until core experience is polished. |
| **Multiple LLM backends (OpenAI API, etc.)** | Dilutes the local-first story. Ollama already supports swapping models. Revisit if users request it. |
| **File/audio drag-and-drop transcription** | Different use case (batch transcription vs live dictation). Would need separate UI. |
| **Custom vocabulary/dictionary** | WhisperKit doesn't natively support this; would require post-processing heuristics. Complex for uncertain payoff. |
| **Floating text preview before pasting** | Superseded by real-time preview in NudgePanel (#3) + copy-only mode (#4). |
| **Multiple Whisper model sizes** | Nice-to-have for power users. WhisperKit auto-selects a reasonable default. Low user demand signal. |
| **Export history (CSV/JSON)** | Low demand. History is already persisted as JSON internally — a manual export is trivial if needed later. |
| **Word count / usage stats** | Vanity metric. Low impact on core workflow. |
| **Double-tap hotkey trigger** | Niche interaction pattern. Current press-and-hold / toggle works well. |

---

## Recommended Execution Order

```
Phase 1 (Polish):    UX Bug Fixes & Quick Wins
Phase 2 (Unlock):    Multi-Language + Dictation Modes + Copy-Only Mode + Re-Paste
Phase 3 (Delight):   Real-Time Preview + Auto-Stop on Silence
Phase 4 (Magic):     App-Aware Context Switching
```

Each phase should be shippable independently. Phase 1 is a prerequisite for user trust. Phase 2 unlocks the two biggest competitive advantages with minimal effort. Phase 3 fills the biggest UX gaps. Phase 4 is the differentiator that makes Parrote feel intelligent.
