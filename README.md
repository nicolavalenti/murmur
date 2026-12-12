# murmur

AI-powered push-to-talk dictation for macOS (Apple Silicon). Hold a hotkey, speak, release. Polished text lands wherever your cursor is.

Transcription runs either on-device via [mlx-whisper](https://github.com/ml-explore/mlx-examples) (no audio leaves your Mac) or via [Groq](https://groq.com)'s Whisper API (higher accuracy, same latency). An LLM cleans up the transcript: fixing punctuation, removing filler words, preserving your tone. Polishing runs via Groq by default (~200ms) or any [OpenRouter](https://openrouter.ai) model as fallback, and can be disabled entirely. Both backends are switchable from the Settings window. Total API cost runs around $0.30/month at typical daily use: 50x cheaper than Wispr Flow ($15/month). Latency is 1–2 seconds end-to-end.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-black) ![Apple Silicon](https://img.shields.io/badge/Apple%20Silicon-required-red)

![Murmur demo](assets/demo.gif)

---

## How it works

```
hold hotkey → record → release → transcribe → polish → paste
```

- **Backend**: Python + FastAPI, runs locally on port 8765
- **Frontend**: SwiftUI menu-bar app, floating pill indicator, global hotkey
- **Transcription**: local mlx-whisper (on-device, ~400ms) or Groq `whisper-large-v3` API (~300ms, higher accuracy)
- **Polishing**: Groq (default: `meta-llama/llama-4-scout-17b-16e-instruct`, ~200ms), any OpenRouter model (~1s), or off

### Speed optimisations

- **VAD silence trim** — leading/trailing silence is cut before transcription. Saves ~20–28% on 20s+ clips (measured: 30s → ~22s of audio sent to Whisper).
- **Skip polish on short clips** — transcripts under `polish_min_chars` (default 30) skip the LLM round-trip entirely. Saves ~150–200ms on one-line replies; Whisper already punctuates short utterances reasonably well.
- **Vocabulary biasing** — proper nouns and jargon (e.g. `Nordic Loop`, `Claude Code`) hint the Whisper decoder toward correct spellings via `initial_prompt`.
- **Word substitutions** — whole-word, case-insensitive replacements applied after polish (e.g. `slash` → `/`).

---

## Requirements

- macOS 13 Ventura or later, Apple Silicon (M1/M2/M3/M4)
- Python 3.12
- Xcode Command Line Tools
- A [Groq](https://console.groq.com) API key (recommended) or an [OpenRouter](https://openrouter.ai) API key

Install Xcode CLT if you don't have it:

```bash
xcode-select --install
```

---

## Setup

### 1. Backend

```bash
cd backend
python3.12 -m venv .venv
source .venv/bin/activate
pip install -e .
```

First run downloads the Whisper model (~150 MB) to your Hugging Face cache.

Create `~/.murmur/config.json` and add your API key. Groq is recommended for speed:

```json
{
  "groq_api_key": "gsk_..."
}
```

Or use OpenRouter as fallback:

```json
{
  "openrouter_api_key": "sk-or-..."
}
```

Or set via environment variables:

```bash
export GROQ_API_KEY=gsk_...
# or
export OPENROUTER_API_KEY=sk-or-...
```

### 2. Build the app

```bash
cd mac
./build-app.sh
cp -R build.noindex/Murmur.app /Applications/
open /Applications/Murmur.app
```

The script compiles the Swift binary, assembles the `.app` bundle, and code-signs it.

---

## First-launch permissions

macOS will ask for two permissions:

### Microphone
Granted automatically on first recording attempt. Allow it when prompted.

### Accessibility (required for auto-paste)

Murmur simulates ⌘V to paste transcribed text into your focused app. macOS requires Accessibility permission for this.

> **Important — read this before granting Accessibility permission:**
>
> By default, `build-app.sh` signs the app with an ad-hoc signature (`--sign -`), which uses the binary's hash as its identity. **macOS ties Accessibility permission to this hash**, so every time you rebuild the app, macOS treats it as a new app and revokes the permission.
>
> **Fix: create a local code-signing certificate once.** This gives the app a stable identity that survives rebuilds.
>
> 1. Open **Keychain Access** → menu bar → **Keychain Access → Certificate Assistant → Create a Certificate**
> 2. Name: `Murmur Dev` · Identity Type: **Self Signed Root** · Certificate Type: **Code Signing**
> 3. Leave "Let me override defaults" **off** → click **Create**
> 4. Rebuild: `./build-app.sh && cp -R build.noindex/Murmur.app /Applications/`
> 5. Go to **System Settings → Privacy & Security → Accessibility**
> 6. Remove any existing Murmur entry (− button), then relaunch Murmur and grant permission
>
> After this one-time setup, Accessibility permission persists across all future rebuilds.

---

## Usage

- **Hold** your hotkey → pill appears at the bottom of your screen
- **Speak** → waveform animates with your voice
- **Release** → transcription + polishing runs (~1–2s depending on clip length)
- Text is pasted directly into whatever app was focused

### Changing the hotkey

Click the Murmur icon in the menu bar → **Settings** → click the hotkey button and press any key or combination. Supports bare keys (F5), combos (⌥Space), and modifier-only (fn, ⌥).

---

## Configuration

Config file: `~/.murmur/config.json`

| Key | Default | Description |
|-----|---------|-------------|
| `groq_api_key` | `""` | Groq API key — used for transcription (if Groq backend) and polishing |
| `openrouter_api_key` | `""` | OpenRouter API key (polish fallback) |
| `transcription_backend` | `local` | `local` (mlx-whisper on-device) or `groq` (Groq Whisper API) |
| `polishing_backend` | `auto` | `auto` (Groq if key set, else OpenRouter), `groq`, `openrouter`, or `off` |
| `polishing_model` | `meta-llama/llama-4-scout-17b-16e-instruct` | Model ID for polishing |
| `whisper_model` | `mlx-community/whisper-small-mlx` | mlx-whisper model (local backend only) |
| `polishing_prompt` | *(built-in)* | System prompt for polishing |
| `language` | `en` | Whisper language code (pin to avoid misdetection) |
| `vocabulary` | `["Nordic Loop", "Claude Code"]` | Phrases biased into Whisper's decoder |
| `substitutions` | `{"slash": "/"}` | Whole-word replacements applied after polish |
| `polish_min_chars` | `30` | Skip polish LLM call below this transcript length (0 = always polish) |

---

## Project structure

```
murmur/
├── backend/           # Python FastAPI server
│   ├── murmur/
│   │   ├── server.py  # HTTP endpoints
│   │   ├── audio.py   # Recording + RMS level
│   │   ├── transcribe.py
│   │   └── polish.py  # Groq / OpenRouter client
│   └── pyproject.toml
└── mac/               # SwiftUI app
    ├── Sources/Murmur/
    │   ├── AppDelegate.swift
    │   ├── PillController.swift   # State machine + window management
    │   ├── PillView.swift         # Floating indicator UI
    │   ├── Waveform.swift         # Animated audio bars
    │   ├── HotkeyManager.swift    # Global hotkey (Carbon)
    │   ├── BackendClient.swift    # HTTP client
    │   ├── BackendProcess.swift   # Spawns Python as child process
    │   └── Paster.swift           # CGEvent ⌘V simulation
    ├── Info.plist
    ├── build-app.sh
    └── AppIcon.icns
```

---

## Known issues

- **Auto-paste doesn't work after rebuilding** — see the Accessibility section above. Ad-hoc signing is the cause; the local certificate fix resolves it permanently.
- **Backend startup takes ~2s** — the Python server starts when Murmur launches. If you trigger the hotkey immediately on launch, you may get a "start failed" error. Wait a moment.
- **No cancel mid-recording** — releasing the hotkey always commits the transcription. Escape to cancel is not implemented yet.

---

## License

MIT
