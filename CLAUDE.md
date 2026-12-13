# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

### Backend (Python)

```bash
cd backend
source .venv/bin/activate

# Run the server directly (normally started automatically by the Swift app)
murmur-server

# One-shot CLI transcription (microphone → stdout)
murmur-cli

# Install the exact versions known to work (requirements.lock), then Murmur itself
pip install -r requirements.lock && pip install -e . --no-deps

# After an intentional upgrade that works, refresh the lock
pip freeze --exclude-editable > requirements.lock
```

`pyproject.toml` lists what Murmur needs; `requirements.lock` pins every package, including indirect ones, to versions that ran together. Install from the lock so a reinstall can't pull a version that breaks something. `requirements.txt` is a stale copy from the first release (no parakeet-mlx); don't use it.

### Mac app (Swift)

All commands run from `mac/`:

```bash
# Build release binary + assemble .app bundle + sign
./build-app.sh

# Install (quit the running app first)
rm -rf /Applications/Murmur.app && cp -R build.noindex/Murmur.app /Applications/

# Compile only (faster, no bundle)
swift build -c release

# Debug build
swift build
```

There are no automated tests in either component.

## Architecture

Murmur is two separate processes: a Python FastAPI server and a SwiftUI menu-bar app. They communicate over localhost HTTP.

### Flow

```
hold hotkey → startRecording() → POST /start_recording
speak       → GET /level (polled 20Hz) → waveform amplitude
release     → POST /stop_recording → VAD trim → transcribe (Parakeet or Whisper on device, or Groq)
             → polish (Groq, skipped on short clips) → substitutions → JSON
             Swift sets clipboard (NSPasteboard) → reactivates original app → simulates ⌘V
```

### Pipeline stages (post-stop)

- **VAD trim** (`vad.py`) — RMS-based leading/trailing silence cut, 50ms windows, adaptive threshold (5% of peak + 0.005 floor), 200ms padding. Pure numpy. Saves ~20–28% transcribe time on 20s+ clips. Bench: `backend/bench_vad.py`.
- **Transcribe (local)** — engine picked by `language`: Parakeet v3 (`parakeet-mlx`) for `parakeet_languages` (en, fr, de, it, es), Whisper (`whisper_model`, large-v3-turbo) for the rest (sv, hu). Benchmark behind the split is in `config.py`. Parakeet failure falls back to Whisper. The current language's engine is warmed at startup and on language/engine change. Whisper is pinned to `language`; Parakeet detects it. `vocabulary` biases Whisper via `initial_prompt`; Parakeet takes no hints, so the polish step also gets the vocabulary as preferred spellings.
- **Transcribe (groq)** — Groq `whisper-large-v3`. Free tier allows 20 requests per minute.
- **Polish** — skipped when transcript is shorter than `polish_min_chars` (default 30). Transcript wrapped in `<transcript>...</transcript>` tags so smaller models (llama-3.1-8b-instant) don't answer questions inside the recording.
- **Substitutions** — applied after polish so the LLM never sees the symbol form. Whole-word, case-insensitive, longest-key-first.

### Python backend (`backend/murmur/`)

- `server.py` — FastAPI app. Single-user; all state is module-level (`_recorder`, `_cfg`). Endpoints: `/start_recording`, `/stop_recording`, `/level`, `/settings` (GET/POST), `/status`.
- `audio.py` — `Recorder` class wrapping sounddevice; records float32 mono at 16kHz into a list of numpy arrays.
- `transcribe.py` — wrappers for mlx-whisper, Parakeet (parakeet-mlx, greedy decoding) and Groq. Lazy imports so server startup is fast. Expects 16kHz audio.
- `polish.py` — sends the raw transcript to Groq or OpenRouter via httpx, chosen by `polishing_backend` in config (`auto` prefers Groq when `groq_api_key` is set). Skipped if `model` is falsy.
- `config.py` — loads/saves `~/.murmur/config.json`. Falls back to env vars.

Config file lives at `~/.murmur/config.json`. Override backend dir with `MURMUR_BACKEND_DIR` env var (default: `~/Projects/murmur/backend`).

### Swift app (`mac/Sources/Murmur/`)

- `AppDelegate.swift` — wires everything together. Starts `BackendProcess`, creates `PillController` and `HotkeyManager`, owns `SettingsStore` and `SettingsWindowController`.
- `BackendProcess.swift` — spawns `murmur-server` via `/bin/zsh -lc` (login shell for PATH). Uses `exec` so SIGTERM on app quit reaches uvicorn directly.
- `PillController.swift` — state machine (`hidden → recording → processing → done/error → hidden`). Owns the floating pill window. Captures `frontmostApplication` before recording, reactivates it before pasting.
- `HotkeyManager.swift` — wraps the HotKey package (Carbon RegisterEventHotKey). Reconfigurable at runtime via `reload(key:modifiers:)` — replacing the `HotKey` instance unregisters the old Carbon binding.
- `SettingsStore.swift` — `@MainActor ObservableObject`. Holds hotkey config (persisted to UserDefaults) and polishing model name (fetched from `/settings`). Changing key/modifiers publishes to Combine, debounced 150ms before HotkeyManager reload.
- `BackendClient.swift` — `actor` wrapping URLSession. All HTTP calls to the backend.
- `Paster.swift` — CGEvent simulation of ⌘V at `.cghidEventTap` level. Requires Accessibility permission.
- `PillView.swift` / `Waveform.swift` — SwiftUI floating indicator. Window is borderless, `level = .floating`, `hasShadow = false` (shadow is drawn inside SwiftUI to follow the pill shape).

### Key constraints

- **Accessibility permission** is tied to the app's code signature. Rebuilding with ad-hoc signing (`--sign -`) revokes it every time. Use the `Murmur Dev` self-signed cert in Keychain Access. The build script auto-detects it.
- **Backend API is token-locked.** The Swift app makes a random token each launch (`BackendAuth` in `BackendClient.swift`), passes it as `MURMUR_TOKEN`, and sends it as `X-Murmur-Token` on every request; the backend returns 401 without it. `murmur-server` run by hand has no token and stays open (it prints a warning). So `curl localhost:8765/...` against the app's backend gets 401 by design.
- **Clipboard must be set from Swift** (NSPasteboard), not from Python. pyperclip can't reach the macOS pasteboard when Python runs as a child process of a `.app`.
- **`LSUIElement = true`** in Info.plist makes this a menu-bar-only app (no Dock icon). `applicationShouldHandleReopen` is the only way back in when the app is already running.
- The Swift app is an SPM executable (`main.swift` with top-level code), not a `@main` struct — this allows setting `activationPolicy(.accessory)` before the run loop starts.
