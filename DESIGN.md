# Murmur design

Murmur turns what you say into text. The design says that and nothing else.

## The mark: Quoted

Two quote marks. Your words, quoted back to you.

- **Left mark, Paper:** what you said.
- **Right mark, Murmur Red:** the accent. The same red the pill uses for its time warning.

The mark has to read without a caption. If a new surface needs an explanation, the design is wrong.

## Colour

| Token | Hex | Swift | Use |
|---|---|---|---|
| Ink | `#0A0A0A` | `Color(red: 0.04, green: 0.04, blue: 0.04)` | Pill fill, icon body bottom |
| Graphite | `#2A2A2C` | n/a | Icon body top (gradient start) |
| Paper | `#F0F0F0` | `Color(red: 0.94, green: 0.94, blue: 0.94)` | Waveform, text on Ink, left quote |
| Murmur Red | `#FF4545` | `Color(red: 1.0, green: 0.27, blue: 0.27)` | Right quote, switches that are on, recording dot, pill time warning, warnings in menus |
| Muted | primary at 78% | `Brand.muted` | Secondary text. Measured 5.3 to 6.7:1 in light and dark; system `.secondary` measured 3.8:1 on cards and fails |

Rules:

- Red marks what is on or live: the mark's accent, a switch that is on, the recording dot, an urgent state. Never decoration, never text.
- Dark surfaces are Ink, never pure black. Light text is Paper, never pure white.
- Everything else (settings window, menus) uses system colours so it follows light and dark mode. Tokens live in `Brand.swift`; views never hardcode hex.

## Type

- System font (SF Pro) everywhere. No custom fonts in the app.
- New York (Apple's built-in serif, `design: .serif`) for settings page titles only, regular weight, 30pt.
- SF Mono for keys, hotkeys and anything the user typed.
- Weights: regular for body, semibold for titles. Nothing heavier.

## App icon

Source of truth: `mac/icon/make-icons.swift`. It draws the icon from code.

| Part | Spec (1024 grid, y down) |
|---|---|
| Body | 824 x 824 at (100, 100), corner radius 185 |
| Fill | Linear gradient, Graphite at top to Ink at bottom |
| Rim | 3pt stroke, white at 8%, only at 64px and up |
| Shadow | Black 30%, blur 28, 10 down |
| Left quote | Head centre (390, 440), radius 96, Paper |
| Right quote | Head centre (634, 440), radius 96, Murmur Red |

Each quote mark is a circle of radius r plus a tail: from (cx + r, cy), curve to (cx − 0.55r, cy + 2.6r), curve back to (cx, cy + r).

Regenerate after any change:

```bash
cd mac
swift icon/make-icons.swift
iconutil -c icns icon/AppIcon.iconset -o AppIcon.icns
```

## Menu bar glyph

- Same two quote marks, both solid, on an 18pt grid (head radius 2.4, centres at x 5.5 and 11.7, y 6.6).
- Template image (`isTemplate = true`): no colour, macOS tints it for light and dark menu bars.
- Files: `mac/murmur_menubar.png` (18px) and `@2x` (36px), written by the same script.

## Menu bar menu

Order, top to bottom:

```
Murmur                         header, semibold, disabled
Hold ⌃ ⌥ Space to dictate      hint, disabled, follows the live hotkey; adds "in Italian" when not English
──────────
Paste last dictation           pastes into the app in front; disabled when history is empty
Recent dictations ▸            last 10 as "App · first 50 characters…", click copies; Clear history at the bottom
──────────
Language ▸                     English, then French, German, Hungarian, Italian, Spanish, Swedish; checkmark on the current one
──────────
Settings…                ⌘,
──────────
⚠ Grant Accessibility access…   only when missing, SF Symbol in Murmur Red
──────────
Quit Murmur              ⌘Q
Force Quit
```

Rules:

- Sentence case. Product name is always "Murmur", capital M.
- An ellipsis (…) only when the item opens a window or asks for something.
- Icons are SF Symbols, never emoji.
- The hint changes the moment the hotkey changes in Settings.
- Language is the same setting as Settings → General → Language. English is the default and sits first; the rest are alphabetical. Murmur transcribes and polishes in the chosen language and never translates.
- History keeps the last 50 dictations as text only (no audio) in `~/.murmur/history.json`, owner-readable only. Every result is saved before it is pasted, so a paste that misses is never lost.

## Settings window

A sidebar window, 760 x 600, full height sidebar under the traffic lights (transparent title bar).

- **Sidebar** (208pt, native sidebar material): the mark at 30pt plus "Murmur" at the top, one row per page (SF Symbol + label, 32pt tall, 8pt corners), the live hotkey hint at the bottom. Selected row: semibold, primary text, primary at 10% fill. Hover: primary at 5% fill.
- **Pages:** General (hotkey, language, microphone, startup, context), Dictionary (words), Models (transcription, polishing), About (version, permissions, config file).
- **Page header:** New York 30pt title, one sentence in Muted under it.
- **Hotkey panel:** the one Ink panel in the window. 18pt corners, keycaps in SF Mono 18pt on white at 8%, a Paper capsule "Change" button. While recording: pulsing red dot and "Press any key or combination".
- **Sections:** semibold 13pt title above a container with 14pt corners, primary at 4% fill, primary at 9% border. Rows: title 13pt medium, explanation 11.5pt Muted on the left, control on the right.
- **Language:** all seven languages always visible as buttons, four per row, equal width, 32pt tall, 8pt corners. Unselected: primary at 12% border, primary at 5% fill on hover. Selected: semibold, Ink fill with Paper text in light mode, Paper fill with Ink text in dark mode (the Change button's pair). No dropdown: switching language is frequent.
- **Dictionary:** an add field (32pt, 8pt corners, primary at 3% fill, 12% border, 35% when focused) with an Add button in the inverted pair, Enter adds. Words are chips that wrap: 30pt tall, 8pt corners, primary at 5% fill (8% on hover), 12% border, Muted `xmark` that turns primary on hover. Typing an existing word in another case fixes its spelling instead of adding a duplicate.
- **Controls** are native switches, sliders and buttons, tinted Murmur Red where they have a tint. Dropdowns are the one custom control (`SelectMenu`): current value in 13pt medium plus a Muted `chevron.up.chevron.down`, 30pt tall, 8pt corners, primary at 3% fill (7% on hover) and 12% border. They open a native menu with a checkmark on the current option. No system blue popup buttons.

## Motion

| Token | Curve | Duration | Use |
|---|---|---|---|
| `Motion.enter` | `timingCurve(0.23, 1, 0.32, 1)` | 0.2s | Page crossfade, hotkey panel state, new keycaps |
| `Motion.move` | `timingCurve(0.77, 0, 0.175, 1)` | 0.25s | Sidebar highlight sliding between rows |
| `Motion.hover` | `timingCurve(0.25, 0.1, 0.25, 1)` | 0.15s | Hover fills |

- Recording pulse: ease in out, 0.9s, repeating. Same rhythm in the pill and the settings window.
- Reduce Motion: keep fades, drop slides, scales and pulses.
- Nothing triggered by the hotkey animates in the settings window. The pill is the only thing that moves while you dictate.

## The pill

The floating indicator while recording. Lives in `PillView.swift`.

- 124 x 26pt capsule, Ink fill, black shadow at 50%, radius 9, 4 down.
- Pulsing dot, waveform and timer, all in Paper. The dot and timer turn Murmur Red at 9:30, 30 seconds before the 10 minute limit.
- Appears with a spring (response 0.28, damping 0.6), scaling up from 0.4.

### Messages

When something goes wrong the pill shows a few plain words instead of an error, then hides after 2.5s. It widens to fit (up to 208pt) and the text is 10.5pt medium in Paper. A red dot leads the message when the dictation was lost (nothing pasted); no dot when the text still landed. Copy lives in `PillMessage.swift`.

| Message | When | Dot |
|---|---|---|
| Mic unavailable | Recording could not start | red |
| No internet | Groq or OpenRouter unreachable | red |
| Check your API key | Provider rejected the key | red |
| Rate limited, try later | Provider limit hit | red |
| Took too long, try again | Backend timeout or the 35s watchdog | red |
| Restarting, try again | Local backend down or restarting | red |
| Quit and reopen Murmur | App and backend tokens disagree | red |
| Something went wrong | Anything else (details in the log) | red |
| Pasted without polish | Polish failed, raw transcript pasted | none |
| Didn't catch that | Nothing heard; clipboard and history untouched | none |

## Copy

- Short. Say what happens, not how.
- No emoji, no exclamation marks, no em dashes.
- Second person when talking to the user ("Hold ⌥ to dictate"), never "we".

## Don'ts

- No gradients except the icon body.
- No second accent colour.
- No glow, blur or outline effects on the mark.
- Don't recolour the quotes: Paper left, Red right, in that order.
