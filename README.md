# PS2 Cosmic Agent Workspace

[![Swift 6](https://img.shields.io/badge/Swift-6.0-orange.svg?style=flat-square)](https://swift.org)
[![Platform](https://img.shields.io/badge/Platform-macOS%2014.0%2B-blue.svg?style=flat-square)](https://apple.com/macos)
[![Dependencies](https://img.shields.io/badge/Dependencies-Zero-emerald.svg?style=flat-square)](#architecture--tenets)
[![Tests](https://img.shields.io/badge/Tests-49%20Passing-success.svg?style=flat-square)](#running-tests)
[![License](https://img.shields.io/badge/License-MIT-lightgrey.svg?style=flat-square)](LICENSE)

A native macOS autonomous coding assistant environment crafted with **pure Swift 6**, **SwiftUI**, and **zero third-party dependencies**. 

Inspired by the iconic dark cosmic aesthetic and XMB carousel of the PlayStation 2, the workspace pairs nostalgic console visuals with modern developer power: zero-idle CPU overhead, continuation-gated file mutations, an interactive 2D system architect canvas, and local or remote LLM inference.

---

<!-- IMAGE PLACEHOLDER: HERO -->
<p align="center">
  <img src="assets/screenshots/hero-workspace.png" alt="PS2 Cosmic Agent Workspace Hero View" width="100%" />
  <br />
  <em>✨ Multi-pane developer workspace running the dark cosmic nebula background, code viewer, live agent chat, and embedded terminal drawer.</em>
</p>

---

## ✨ Key Features

### 🌌 1. XMB Home Deck Carousel
Navigate across your projects, recent files, skills, backups, and settings using console-style arrow key (`←` / `→`) ribbons with instant search and responsive proportional window scaling.
* **Dual Project Navigation**: Seamlessly toggle between bookmarked repositories and live files in the active directory.
* **Translucent Project Initializer**: In-window modal overlay verifying folder cleanliness, seeding architectural specs, and isolating keyboard events.
* **Real-Time Ribbon Diagnostics**: Dynamic `LLM READY` / `LLM OFFLINE` indicator and live hardware clocks.

<!-- IMAGE PLACEHOLDER: HOME DECK CAROUSEL -->
<p align="center">
  <img src="assets/screenshots/home-deck.png" alt="XMB Home Deck Ribbon Carousel" width="90%" />
  <br />
  <em>🎮 The XMB horizontal ribbon menu for project selection, settings, and workspace navigation.</em>
</p>

---

### 💻 2. Modular Multi-Pane Workspace
A flexible, high-density development workspace equipped with:
* **Directory Tree Navigator**: File explorer with language-specific SF Symbol badges and color distinctions.
* **Syntax Code Viewer**: Monospaced line-numbered source editor with automatic agent target file focus.
* **Interactive Terminal Drawer**: Collapsible `/bin/zsh` terminal with command history and ANSI sequence sanitization.
* **Dynamic Pane Controls**: Move, close, or restore panes anytime from the native menu bar or view dropdown.

<!-- IMAGE PLACEHOLDER: MULTI-PANE WORKSPACE -->
<p align="center">
  <img src="assets/screenshots/multi-pane-workspace.png" alt="Multi-Pane Workspace Layout" width="90%" />
  <br />
  <em>🖥️ Cohesive multi-pane developer environment with file tree, code viewer, and interactive terminal drawer.</em>
</p>

---

### 🕸️ 3. 2D Hierarchical Editor Space & Architect Canvas
A spatial architecture workbench rendering system topographies against the cosmic nebula:
* **Two-Tier Depth Hierarchy**: Macro-architecture subsystems (Tier 0) with drill-down into constituent mechanisms (Tier 1) enclosed by margin boundary rails.
* **60 FPS Metal Splines**: Directional cubic Bézier dataflow cables rendered with zero view-tree invalidation overhead.
* **Magnetic Port Snapping**: Isolated circular hit zones with magnetic snapping and bidirectional wire preview.
* **Autonomous LLM Graph Proposals**: Agents inspect components and propose topological refactorings with atomic visual diff review and `⌘ Z` undo.

<!-- IMAGE PLACEHOLDER: EDITOR SPACE CANVAS -->
<p align="center">
  <img src="assets/screenshots/editor-space.png" alt="2D Editor Space Canvas" width="90%" />
  <br />
  <em>📐 Visual node-and-wire architecture editor with cubic Bézier dataflow splines and Tier 1 encapsulation docks.</em>
</p>

---

### 🛡️ 4. Human-in-the-Loop File Approval Gate
* **Zero Unilateral Disk Mutations**: All write operations (`edit_file`, `create_file`) suspend the agent loop via Swift continuations.
* **Visual Diff Cards (`PS2ApprovalCard`)**: Inspect side-by-side or chunked file diffs directly inside the conversation stream.
* **Deterministic Rollbacks**: Timestamped snapshot archives saved automatically in `.agent/backups/` before any applied edit.

<!-- IMAGE PLACEHOLDER: APPROVAL CARD -->
<p align="center">
  <img src="assets/screenshots/approval-gate.png" alt="Human-in-the-Loop Diff Approval Card" width="85%" />
  <br />
  <em>🔒 Inline visual diff review card requiring explicit user approval before files are committed to disk.</em>
</p>

---

### ⚙️ 5. Settings, Wallpapers & LLM Routing
* **Memory-Bounded Wallpaper Library**: Import custom images decoded down to 1080p with a strict `<75MB` process memory footprint and 15MB aggregate cache.
* **Dynamic Contrast-Safe Themes**: Real-time WCAG 2.1 gamma contrast warning badges and emergency reset shortcut (`⌘ + ⌥ + 0`).
* **Flexible Inference Routing**: Non-blocking connectivity for local [Ollama](https://ollama.ai) (e.g. Gemma, Llama) and OpenAI-compatible endpoints.

---

## ⌨️ Essential Keyboard Shortcuts

| Shortcut | Context | Action |
| :--- | :--- | :--- |
| `←` / `→` | Home Deck | Navigate XMB Carousel Items |
| `Return` / `Space` | Home Deck | Launch Selected Item / Project |
| `Tab` | Home Deck | Toggle Focus in/out of Search Bar |
| `⌘ ,` | Universal | Open Settings Subsystem |
| `⌘ =` / `⌘ -` / `⌘ 0` | Universal | Zoom In (+10%) / Zoom Out (-10%) / Reset (100%) |
| `⌘ Z` / `⇧ ⌘ Z` | Editor Space | Undo / Redo Canvas & Graph Proposals |
| `ESC` | Workspace / Settings | Return to Home Deck |
| `⌘ + ⌥ + 0` | Universal | Emergency Theme Reset to PS2 Defaults |

---

## 🚀 Getting Started

### Prerequisites
* **macOS 14.0 (Sonoma)** or **macOS 15.0+ (Sequoia)**
* **Xcode 16.0+** with Swift 6 toolchain
* Local LLM inference server (e.g., [Ollama](https://ollama.ai) running `gemma4:latest` on `http://127.0.0.1:11434`)

### Build & Run
```bash
# Clone the repository
git clone https://github.com/your-username/macos-agent-workspace.git
cd macos-agent-workspace

# Build release binary (Pure Swift 6)
swift build -c release --disable-sandbox

# Run automated test suites (49 passing tests)
swift test --disable-sandbox

# Launch the application
./.build/arm64-apple-macosx/release/AgentApp
```

---

## 🏛️ Architecture & Tenets

```
macos-agent-workspace/
├── Sources/
│   ├── AgentCore/      # Zero-dependency execution engine, actors, diffs, & graph validators
│   └── AgentApp/       # SwiftUI front-end, XMB carousel, Editor Space, & PS2 design system
├── Tests/AgentCoreTests/ # 8 automated test suites (49 tests)
└── docs/               # Guides and detailed architectural RFCs
```

* **Zero Dependencies**: Built solely with native Apple frameworks (`Foundation`, `SwiftUI`, `AppKit`).
* **Swift 6 Strict Concurrency**: Complete thread safety across actors and `@MainActor` UI domains.
* **0.0% Idle CPU**: Truly zero background processor churn when waiting for user interactions.
* **Memory-Bounded**: Decode-time downsampling maintains an ultralight memory footprint under 75MB.

---

## 📚 Documentation & RFCs

* [Editor Space & Architect Canvas Guide](docs/editor-space-guide.md)
* [Architectural RFC Sitemap](docs/designs/SITEMAP.md)
* [2D Hierarchical Editor Space RFC](docs/designs/hierarchical-editor-space-and-architect-canvas.md)
* [Modal Project Creation & Onboarding RFC](docs/designs/modal-project-creation-and-onboarding-sequence.md)
* [Settings Subsystem & Theme Tokens RFC](docs/designs/settings-subsystem-custom-themes-and-models.md)
* [Multi-Pane Workspace & Approval Gate RFC](docs/designs/interactive-agent-workspace-approval-gate.md)

---

## 📄 License

This project is licensed under the [MIT License](LICENSE).
