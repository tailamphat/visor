# Visor

[![Release](https://img.shields.io/github/v/release/tailamphat/visor)](https://github.com/tailamphat/visor/releases/latest)
[![CI](https://github.com/tailamphat/visor/actions/workflows/ci.yml/badge.svg)](https://github.com/tailamphat/visor/actions/workflows/ci.yml)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-0969DA)
[![Homebrew](https://img.shields.io/badge/brew-tailamphat%2Ftap%2Fvisor-B5532F)](#install)
[![License: MIT](https://img.shields.io/badge/license-MIT-0969DA)](LICENSE)

A small, fast macOS notch app for people who work with AI agents. Hover the notch to open it.

<img src="docs/assets/demo-approval.gif" width="720" alt="An agent asks to run git push; the notch opens with Allow and Deny, and Return allows it">

**Website:** https://tailamphat.github.io/visor/ (try the notch in your browser).

| **Say yes from the notch** | **Every agent at a glance** | **Know before you run out** |
|---|---|---|
| Allow, deny or always allow, with Return / A / Esc. | Claude Code, Copilot, Codex, Gemini, OpenCode, Antigravity. | Limits, pace and spend; time left in the closed notch. |

**Also**

| | |
|---|---|
| **While you were away**: one card on unlock | **Stuck and clash**: a peek before it costs you |
| **Limit handoff**: who has room, and a note | **Every token**: six tools, one chart |
| **Key spotted**: a peek, named only by kind | **The Office**: your sessions at work |

Stays on your Mac. No account, no AI inside, keys shown only by kind, ~0% CPU at rest.

All 30+ features: [docs/features.md](docs/features.md)

## Requirements

- macOS 14 or later, on a Mac with a notch.
- At least one agent: Claude Code, Copilot CLI, Antigravity CLI (`agy`), Codex CLI, Gemini CLI or OpenCode.
- To build from source: the Command Line Tools (Xcode not required).

## Getting started

### Install

```sh
brew install --cask tailamphat/tap/visor
```

Visor is signed ad hoc, not notarized; the cask clears the quarantine flag for you. If you install it another way and macOS says "Visor is damaged", run `xattr -dr com.apple.quarantine /Applications/Visor.app`.

### Connect your agents

1. Launch Visor and choose **Connect your agents** in the notch (or the menu bar icon).
2. Hover the notch to open it. Click the icons in its header to switch tabs.
3. macOS asks for Accessibility (pasting, some shortcuts) and Automation (music controls) the first time you use those features.

### Shortcuts

| Shortcut | Where | Does |
|---|---|---|
| ⌘⇧V | Anywhere | Open the clipboard |
| ↑ / ↓, Return | Clipboard | Pick and paste into the app you were in |
| ⌥Return | Clipboard | Paste as plain text |
| ⌘P | Clipboard | Pin or unpin |
| ⌫ | Clipboard | Delete |
| ⌘Z | Clipboard | Undo a delete |
| ⌘C | Clipboard | Copy without pasting |
| Esc | Clipboard | Clear the search, or close |
| Return / A / Esc | Approval card | Allow / Always allow / Deny |

### Updates and uninstall

Visor checks for updates every 6 hours, downloads in the background and installs when it quits. **Restart to Update** in the menu installs now; **Install Updates Automatically** turns this off. Visor was called Notchboard; on first launch it moves Notchboard's files and hooks.

```sh
brew uninstall --cask visor
```

## Privacy

- **Stays on your Mac**: agent events (sent over a local socket), transcripts, clipboard history and music.
- **Network**: only the usage APIs of the tools you connect (`api.anthropic.com`, GitHub's Copilot API, `opencode.ai`), the Claude and GitHub status pages, and the release radar's public feeds (`registry.npmjs.org`, `formulae.brew.sh`, `api.github.com`, no sign-in).
- **Sign-ins**: read from the keychain or `gh` when needed, never stored, written or refreshed.
- **Writes**: a hook entry in each connected agent's settings (with a backup) and `~/Library/Application Support/Visor/`. The hook always exits 0, so agents never wait on Visor.

Every source, endpoint and refresh interval: [docs/how-it-works.md](docs/how-it-works.md).

## Contributing

```sh
./scripts/bundle.sh --open   # build build/Visor.app and launch it
scripts/test.sh              # unit tests (use this, not swift test)
```

- Test first; commits follow [Conventional Commits](https://www.conventionalcommits.org), e.g. `feat(usage): show Copilot premium requests`.
- [docs/architecture.md](docs/architecture.md): module map, data flows and recipes for adding features.
- [docs/workflow.md](docs/workflow.md): how the Claude Code skills and agents take a request to a pushed commit.
- [CLAUDE.md](CLAUDE.md): project rules, toolchain notes, releasing and testing without a mouse.
- [docs/plugins.md](docs/plugins.md): writing plugins.
- `swift scripts/make-icon.swift` draws the app and menu bar icons; it also writes `AppIcon-Dev.icns`, `AppIcon-Dev-1024.png` and `MenuIcon-Dev.png`, which bundles without `VISOR_RELEASE=1` use.
- [docs/design-system.html](docs/design-system.html): the design system, live: colours, type, spacing and shared components with their SwiftUI and plugin code ([online](https://tailamphat.github.io/visor/design-system.html)).

## License

MIT
