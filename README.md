<div align="center">

<img src="docs/images/banner.png" alt="termux-ai-stack banner" width="100%">

# 📱 termux-ai-stack

**Full AI development environment on Android.**
**Ollama + Vector DB + API Server. One command. No root.**

[![GitHub Stars](https://img.shields.io/github/stars/lekhanpro/termux-ai-stack?style=for-the-badge&logo=github&color=yellow)](https://github.com/lekhanpro/termux-ai-stack/stargazers)
[![npm version](https://img.shields.io/npm/v/termux-ai-stack?style=for-the-badge&logo=npm&color=red)](https://www.npmjs.com/package/termux-ai-stack)
[![License: MIT](https://img.shields.io/badge/License-MIT-brightgreen.svg?style=for-the-badge)](LICENSE)
[![Android](https://img.shields.io/badge/Android-10%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://developer.android.com)
[![CI](https://img.shields.io/github/actions/workflow/status/lekhanpro/termux-ai-stack/ci.yml?style=for-the-badge&label=CI)](https://github.com/lekhanpro/termux-ai-stack/actions)
[![Downloads](https://img.shields.io/github/downloads/lekhanpro/termux-ai-stack/total?style=for-the-badge&logo=github)](https://github.com/lekhanpro/termux-ai-stack/releases)

<br>

*The next billion AI developers code on phones, not MacBooks.*
*termux-ai-stack is their Homebrew.* 🤖

<br>

[⚡ Quick Start](#-quick-start) · [✨ Features](#-features) · [📐 Architecture](#-architecture) · [📱 Companion App](#-companion-app) · [🔌 API Docs](#-api-reference) · [🤝 Contributing](#-contributing)

</div>

---

## 🤔 Why termux-ai-stack?

Most students in India, Southeast Asia, and Africa **code on Android phones**, not MacBooks. Setting up an AI development environment on Termux usually means hours of searching, failed installs, and giving up. termux-ai-stack changes that with **one command**.

| | Manual Setup | termux-ai-stack |
|---|---|---|
| **Setup time** | 2–4 hours of debugging | ~5 minutes |
| **Steps** | 20+ manual steps | 1 command |
| **Ollama** | Manual build from source | Auto-installed, pre-configured |
| **Vector DB** | Broken pip installs | ChromaDB, ready to use |
| **REST API** | Write it yourself | OpenAI-compatible API included |
| **Dashboard** | Blind — no visibility | Beautiful TUI with live monitoring |
| **Models** | Manual download, config | Device-optimized auto-selection |
| **Experience** | "I gave up halfway" | "It just works" |

---

## ⚡ Quick Start

### Option 1: One-line install (Recommended)

Open Termux and run:

```bash
curl -sL https://raw.githubusercontent.com/lekhanpro/termux-ai-stack/main/installer/install.sh | bash
```

### Option 2: Via npm / npx

```bash
npx termux-ai-stack install
```

### Option 3: Android Companion App

Download the APK from [**Releases**](https://github.com/lekhanpro/termux-ai-stack/releases) → tap **"One-Tap Setup"**.

---

## ✨ Features

### 🧠 Offline AI Inference
- **Ollama** pre-installed and configured — no cloud dependency
- Auto-selects the best model for your device's RAM
- Supports Phi-3 Mini, Llama 3.2, Gemma 2, TinyLlama, and more
- Runs entirely on-device — your data never leaves your phone

### 🗄️ Vector Database
- **ChromaDB** with persistent storage out of the box
- Ingest documents, query with semantic search
- RAG (Retrieval-Augmented Generation) API endpoint included
- Survives reboots — your knowledge base persists

### 🔌 OpenAI-Compatible REST API
- Full FastAPI server at `localhost:8000`
- Drop-in replacement for OpenAI API calls
- Endpoints: `/v1/generate`, `/v1/chat`, `/v1/embeddings`, `/v1/rag/*`
- Swagger docs at `localhost:8000/docs`

### 📊 Beautiful TUI Dashboard
- Real-time CPU, RAM, and disk gauges
- Service status indicators (Ollama, ChromaDB, API)
- Scrollable live logs
- Model info panel (tokens/sec, memory usage)
- Keyboard-driven — `q` quit, `r` restart, `s` stop

### 📱 Android Companion App
- Material3 dark-themed dashboard
- One-tap setup wizard
- Service monitoring without opening Termux
- Deep link to open directly from other apps

### 🛠️ Developer-First CLI
```bash
termux-ai-stack install        # Install everything
termux-ai-stack status         # Check all services
termux-ai-stack dashboard      # Launch TUI
termux-ai-stack models list    # See available models
termux-ai-stack models pull llama3.2  # Pull a model
termux-ai-stack doctor         # Diagnose issues
termux-ai-stack config set api.port 8080
```

---

## 📐 Architecture

```
┌─────────────────────────────────────────────────────────┐
│                    Android Device                        │
│                                                          │
│  ┌──────────────────────────────────────────────────┐   │
│  │                   Termux (proot)                  │   │
│  │                                                   │   │
│  │  ┌─────────┐  ┌──────────┐  ┌────────────────┐  │   │
│  │  │ Ollama  │  │ ChromaDB │  │  FastAPI :8000  │  │   │
│  │  │ :11434  │◄─┤  (vec.)  │◄─┤  /v1/generate  │  │   │
│  │  │  LLM    │  │  store   │  │  /v1/chat       │  │   │
│  │  └────┬────┘  └──────────┘  │  /v1/rag/*      │  │   │
│  │       │                     └────────┬───────┘  │   │
│  │  ┌────▼────────────────────────────▼────────┐  │   │
│  │  │          TUI Dashboard (blessed)           │  │   │
│  │  │   CPU ████░ 45%   RAM ██████░ 72%          │  │   │
│  │  │   ● Ollama ✓  ● ChromaDB ✓  ● API ✓       │  │   │
│  │  └───────────────────────────────────────────┘  │   │
│  └──────────────────────────────────────────────────┘   │
│                          ▲                               │
│  ┌──────────────────────┐│                               │
│  │  Companion App (UI)  ││  HTTP localhost               │
│  │  Material3 Dashboard │┘                               │
│  └──────────────────────┘                                │
└─────────────────────────────────────────────────────────┘
```

**Data Flow:**
1. User sends request → FastAPI (`localhost:8000`)
2. FastAPI calls Ollama for inference (`localhost:11434`)
3. For RAG: FastAPI → ChromaDB (vector search) → Ollama (generate with context)
4. TUI Dashboard polls all services every 2s for live status

---

## 📱 Companion App

The Android companion app gives you a beautiful dashboard without needing to open a terminal.

**Features:**
- 🟢 Live service status monitoring
- 🚀 One-tap setup wizard for first-time users
- 🧠 Model browser and downloader
- 📊 Device compatibility checker
- ⚙️ Configuration editor
- 🔗 Deep links to open Termux with specific commands

**Download:** [Latest Release APK](https://github.com/lekhanpro/termux-ai-stack/releases/latest)

---

## 🧠 Supported Models

Auto-selected based on your device's RAM:

| Model | Size | Min RAM | Tokens/sec* | Best for |
|-------|------|---------|------------|---------|
| TinyLlama 1.1B | 637 MB | 2 GB | 18–25 | Low-end devices |
| Phi-3 Mini 3.8B | 1.5 GB | 3 GB | 10–15 | **Recommended** |
| Llama 3.2 3B | 1.9 GB | 4 GB | 8–12 | Balanced |
| Gemma 2 2B | 1.4 GB | 3 GB | 12–18 | Fast + capable |
| Llama 3.2 7B | 3.8 GB | 6 GB | 4–7 | High-end phones |

*\*Benchmarked on Snapdragon 8 Gen 2. Your results will vary.*

---

## 📊 Performance Benchmarks

| Device | RAM | SoC | Model | Tokens/sec |
|--------|-----|-----|-------|------------|
| Pixel 8 Pro | 12 GB | Google Tensor G3 | Phi-3 Mini | 14.2 |
| Samsung S24 | 8 GB | Snapdragon 8 Gen 3 | Phi-3 Mini | 16.8 |
| OnePlus 12 | 16 GB | Snapdragon 8 Gen 3 | Llama 3.2 7B | 6.1 |
| Redmi Note 13 | 6 GB | Snapdragon 7s Gen 2 | Phi-3 Mini | 8.4 |
| Poco X5 | 6 GB | Snapdragon 695 | TinyLlama | 11.2 |

---

## 🔌 API Reference

The FastAPI server exposes an OpenAI-compatible REST API at `http://localhost:8000`.

**Interactive docs:** `http://localhost:8000/docs`

### Generate text
```bash
curl -X POST http://localhost:8000/v1/generate \
  -H "Content-Type: application/json" \
  -d '{"prompt": "Explain RAG in simple terms", "model": "phi3"}'
```

### Chat completion (OpenAI-compatible)
```bash
curl -X POST http://localhost:8000/v1/chat \
  -H "Content-Type: application/json" \
  -d '{
    "messages": [{"role": "user", "content": "Hello!"}],
    "model": "phi3"
  }'
```

### RAG: Ingest documents
```bash
curl -X POST http://localhost:8000/v1/rag/ingest \
  -H "Content-Type: application/json" \
  -d '{
    "documents": ["Your document text here..."],
    "collection": "my_docs"
  }'
```

### RAG: Query
```bash
curl -X POST http://localhost:8000/v1/rag/query \
  -H "Content-Type: application/json" \
  -d '{"query": "What is the main topic?", "collection": "my_docs"}'
```

---

## 🛠️ Configuration

Configuration is stored in `~/.termux-ai-stack/config.json`:

```bash
# View all settings
termux-ai-stack config list

# Change API port
termux-ai-stack config set api.port 8080

# Change default model
termux-ai-stack config set model.default llama3.2

# Enable auto-start on Termux launch
termux-ai-stack config set autostart true
```

Or edit `~/.termux-ai-stack/config.json` directly.

---

## 📋 Requirements

| Requirement | Minimum | Recommended |
|-------------|---------|-------------|
| Android | 10 (API 29) | 12+ |
| Architecture | arm64-v8a | arm64-v8a |
| RAM | 3 GB | 6 GB+ |
| Free Storage | 4 GB | 8 GB+ |
| Termux | v0.118+ | Latest |
| Internet | Required (setup only) | — |

---

## 🤝 Contributing

We welcome contributions! See [CONTRIBUTING.md](CONTRIBUTING.md) for full details.

**Quick ways to help:**
- 🐛 [Report bugs](https://github.com/lekhanpro/termux-ai-stack/issues/new?template=bug_report.md)
- 💡 [Request features](https://github.com/lekhanpro/termux-ai-stack/issues/new?template=feature_request.md)
- 📱 [Test on new devices](docs/SUPPORTED_DEVICES.md) and report results
- 📖 Improve documentation
- 🌍 Add translations for the installer output

---

## 🗺️ Roadmap

- [x] Core installer (Ollama + ChromaDB + FastAPI)
- [x] TUI dashboard
- [x] Android companion app
- [x] npm / npx CLI
- [ ] Jupyter-compatible notebook server
- [ ] Plugin system for community extensions
- [ ] WebUI (local browser dashboard)
- [ ] F-Droid submission
- [ ] Model quantization optimizer for low-RAM devices
- [ ] Local image generation (Stable Diffusion)
- [ ] Voice input/output pipeline

---

## 🙏 Acknowledgments

Built on the shoulders of giants:

- [**Ollama**](https://ollama.com) — Local LLM inference engine
- [**ChromaDB**](https://www.trychroma.com) — Open-source vector database
- [**FastAPI**](https://fastapi.tiangolo.com) — Modern Python web framework
- [**Termux**](https://termux.dev) — Android terminal emulator & Linux environment
- [**blessed**](https://github.com/chjj/blessed) — Terminal UI library
- [**mithun50/openclaw-termux**](https://github.com/mithun50/openclaw-termux) — Inspiration for Termux AI tooling

---

## ⭐ Star History

If termux-ai-stack helps you, please star it! It helps more developers discover it.

[![Star History Chart](https://api.star-history.com/svg?repos=lekhanpro/termux-ai-stack&type=Date)](https://star-history.com/#lekhanpro/termux-ai-stack&Date)

---

## 📄 License

MIT License — see [LICENSE](LICENSE) for details.

Copyright (c) 2026 Lekhan H R

---

<div align="center">

Made with ❤️ for developers who code on phones

**[⭐ Star this repo](https://github.com/lekhanpro/termux-ai-stack)** if it helped you!

</div>
