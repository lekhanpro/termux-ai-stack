<div align="center">

# 📱 termux-ai-stack

**Full AI development environment on Android.**
**Ollama + Vector DB + API Server. One command. No root.**

[![GitHub Stars](https://img.shields.io/github/stars/lekhanpro/termux-ai-stack?style=for-the-badge&logo=github&color=yellow)](https://github.com/lekhanpro/termux-ai-stack/stargazers)
[![License: MIT](https://img.shields.io/badge/License-MIT-brightgreen.svg?style=for-the-badge)](LICENSE)
[![Android](https://img.shields.io/badge/Android-7%2B-3DDC84?style=for-the-badge&logo=android&logoColor=white)](https://developer.android.com)
[![CI](https://img.shields.io/github/actions/workflow/status/lekhanpro/termux-ai-stack/ci.yml?style=for-the-badge&label=CI)](https://github.com/lekhanpro/termux-ai-stack/actions)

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
| **Steps** | Packages, container, Python environment, services, models | 1 command |
| **Ollama** | Install, configure and start it yourself | Installed from the Termux repository, pre-configured |
| **Vector DB** | No ChromaDB wheels for Android, so pip fails | ChromaDB in an Ubuntu container, ready to use |
| **REST API** | Write it yourself | API with OpenAI-compatible endpoints included |
| **Dashboard** | Blind — no visibility | TUI with live monitoring |
| **Models** | Find out what your phone can run | Default model chosen by RAM |

---

## ⚡ Quick Start

### Option 1: One-line install (Recommended)

Install Termux from [F-Droid](https://f-droid.org/en/packages/com.termux/) or [GitHub](https://github.com/termux/termux-app/releases), not from the Play Store. Open it and run:

```bash
curl -fsSL https://raw.githubusercontent.com/lekhanpro/termux-ai-stack/main/installer/install.sh | bash
```

Then start the services:

```bash
termux-ai-stack start
termux-ai-stack status
```

Most of the installation time is downloading: Python packages, an Ubuntu container and a model of 0.6–2.2 GB. Use Wi-Fi.

### Option 2: From a clone

```bash
pkg install git
git clone https://github.com/lekhanpro/termux-ai-stack.git
bash termux-ai-stack/installer/install.sh
```

The installer takes options, which also work with `curl … | bash -s -- <options>`:

| Option | Effect |
|--------|--------|
| `--minimal` | Only Ollama and the CLI |
| `--skip-chromadb` | API server without ChromaDB (no RAG) |
| `--skip-ollama` | No Ollama, no models |
| `--model <name>` | Default model, instead of one chosen by RAM |
| `--port <number>` | API port (default 8000) |
| `--yes` | Do not ask for confirmation |

Run the installer again to update; it keeps your settings. `termux-ai-stack uninstall` removes everything; `--keep-models` and `--keep-config` keep those parts.

### Option 3: Android Companion App

The app's **"One-Tap Setup"** guides you through installing Termux and running the command above. See [Companion App](#-companion-app) for how to get it.

---

## ✨ Features

### 🧠 Offline AI Inference
- **Ollama** installed and configured — no cloud dependency
- Chooses a default model that fits your device's RAM
- Supports Phi-3 Mini, Llama 3.2, Gemma 2, TinyLlama, and more
- Runs entirely on-device — you need the internet only for downloads

### 🗄️ Vector Database
- **ChromaDB** with persistent storage out of the box
- Ingest documents, query with semantic search
- RAG (Retrieval-Augmented Generation) API endpoint included
- Stored on disk — your knowledge base survives reboots

### 🔌 OpenAI-Compatible REST API
- FastAPI server at `localhost:8000`
- `/v1/chat/completions` (with streaming) and `/v1/embeddings` work with OpenAI clients
- Also `/v1/generate`, `/v1/chat`, `/v1/rag/*`, `/v1/models` and `/v1/stats`
- Listens only on the phone itself, unless you change it
- Swagger docs at `localhost:8000/docs`

### 📊 Beautiful TUI Dashboard
- Live CPU, RAM, and disk gauges
- Service status indicators (Ollama, ChromaDB, API)
- Scrollable live logs
- Installed models, with those loaded in memory marked
- Fits phone screens in portrait
- Keyboard-driven — `t` start, `s` stop, `r` restart, `d` diagnose, `h` help, `q` quit

### 📱 Android Companion App
- Material3 dark-themed dashboard
- Setup wizard
- Service monitoring without opening Termux
- Opens from other apps through `termux-ai-stack://` links

### 🛠️ Developer-First CLI
```bash
termux-ai-stack install        # Install everything
termux-ai-stack start          # Start all services (also: stop, restart)
termux-ai-stack status         # Check all services
termux-ai-stack dashboard      # Launch TUI
termux-ai-stack models list    # Installed models
termux-ai-stack models recommend      # Models that fit your RAM
termux-ai-stack models pull llama3.2:1b
termux-ai-stack doctor --fix   # Diagnose issues, with suggested fixes
termux-ai-stack config set api.port 8080
```

---

## 📐 Architecture

```
┌──────────────────────────────────────────────────────────┐
│ Android device                                           │
│                                                          │
│  ┌────────────────────────────────────────────────────┐  │
│  │ Termux                                             │  │
│  │                                                    │  │
│  │  ┌───────────────┐    ┌─────────────────────────┐  │  │
│  │  │ Ollama :11434 │    │ Ubuntu (proot-distro)   │  │  │
│  │  │ LLM and       │◄───┤                         │  │  │
│  │  │ embeddings    │    │  FastAPI :8000          │  │  │
│  │  └───────────────┘    │     │                   │  │  │
│  │                       │     ▼                   │  │  │
│  │  ┌───────────────┐    │  ChromaDB :8100         │  │  │
│  │  │ CLI and TUI   │───►│  vector store           │  │  │
│  │  │ dashboard     │    └─────────────▲───────────┘  │  │
│  │  └───────────────┘                  │              │  │
│  └─────────────────────────────────────┼──────────────┘  │
│                                        │ HTTP :8000      │
│  ┌─────────────────────────────────────┴──────────────┐  │
│  │ Companion app (Material3)                          │  │
│  └────────────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────────────┘
```

Ollama and the CLI run directly in Termux. The API server and ChromaDB run in an Ubuntu container, because their Python packages have no Android builds. The container needs no root.

**Data Flow:**
1. User sends request → FastAPI (`localhost:8000`)
2. FastAPI calls Ollama for inference (`localhost:11434`)
3. For RAG: FastAPI → ChromaDB (vector search) → Ollama (generate with context)
4. The dashboard polls all services every 2s for live status

---

## 📱 Companion App

The Android companion app shows your stack without needing to open a terminal. Commands still run in Termux: the app copies them and opens Termux, where you paste.

**Features:**
- 🟢 Live service status monitoring
- 🚀 Setup wizard for first-time users
- 🧠 Model browser and downloader
- 📊 Device compatibility checker
- ⚙️ Connection settings (API port and key)
- 🔗 Start, stop and diagnose commands, ready to paste in Termux

**Get it:** when there is a release, its APK is on the [Releases](https://github.com/lekhanpro/termux-ai-stack/releases) page. Until then, build it (JDK 17 and the Android SDK are needed):

```bash
cd android
./gradlew assembleDebug   # app/build/outputs/apk/debug/app-debug.apk
```

---

## 🧠 Supported Models

Any model from the [Ollama library](https://ollama.com/library) that fits in memory works. These are the ones that `termux-ai-stack models recommend` knows:

| Model | Download | RAM of the phone | Notes |
|-------|----------|------------------|-------|
| `tinyllama:1.1b` | 0.6 GB | 3 GB | Default below 4 GB |
| `qwen2.5:1.5b` | 1.0 GB | 3 GB | |
| `llama3.2:1b` | 1.3 GB | 4 GB | Default with 4 GB |
| `gemma2:2b` | 1.6 GB | 4 GB | |
| `llama3.2:3b` | 2.0 GB | 6 GB | |
| `phi3:mini` | 2.2 GB | 6 GB | Default with 6 GB or more |
| `deepseek-coder:6.7b` | 3.8 GB | 8 GB | Code |
| `codellama:7b` | 3.8 GB | 8 GB | Code |
| `mistral:7b` | 4.4 GB | 8 GB | |
| `llama3.1:8b` | 4.9 GB | 12 GB | |

RAG also needs an embedding model, `all-minilm` (46 MB), which the installer downloads.

To measure the speed on your phone, run `ollama run <model> --verbose` while the services run: it prints the tokens per second.

---

## 🔌 API Reference

The FastAPI server listens at `http://localhost:8000`.

**Interactive docs:** `http://localhost:8000/docs`

### Generate text
```bash
curl -X POST http://localhost:8000/v1/generate \
  -H "Content-Type: application/json" \
  -d '{"prompt": "Explain RAG in simple terms"}'
```

Without `"model"`, requests use the default model.

### Chat completion (OpenAI-compatible)
```bash
curl -X POST http://localhost:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"messages": [{"role": "user", "content": "Hello!"}]}'
```

With `"stream": true` it answers with server-sent events, like OpenAI. OpenAI clients work with the base URL `http://localhost:8000/v1`; they need the full model name, and `/v1/models` has its own format.

`/v1/chat` takes the same request, but streams Ollama's newline-delimited JSON.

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

### API key

There is no key by default, and the server answers only to the phone itself. Set a key before you open it to your network:

```bash
termux-ai-stack config set api.key <secret>
termux-ai-stack config set api.host 0.0.0.0
termux-ai-stack restart --only api
```

Clients send the key as `Authorization: Bearer <secret>` or `X-API-Key: <secret>`. The connection is not encrypted, so use only networks that you trust.

---

## 🛠️ Configuration

Configuration is stored in `~/.termux-ai-stack/config.json`:

```bash
# View all settings
termux-ai-stack config list

# Change API port
termux-ai-stack config set api.port 8080

# Change default model
termux-ai-stack config set model.default llama3.2:1b

# Enable auto-start on Termux launch
termux-ai-stack config set autostart true
```

Running services use a new setting after `termux-ai-stack restart`.

---

## 📋 Requirements

| Requirement | Minimum | Recommended |
|-------------|---------|-------------|
| Android | 7 | 12+ |
| Architecture | arm64-v8a | arm64-v8a |
| RAM | 3 GB | 6 GB+ |
| Free Storage | 4 GB | 8 GB+ |
| Termux | From F-Droid or GitHub | Latest |
| Internet | Required (setup and models only) | — |

On ordinary Linux the installer works too. It then needs Node.js 22.13+, Python 3.11+ and Ollama to be installed already.

---

## 🧪 Development

No Android device is needed to work on most of it:

```bash
npm ci && npm run lint && npm test                      # CLI, dashboard, installer

python3 -m venv .venv                                   # Python 3.11 or newer
.venv/bin/pip install -r src/api/requirements-dev.txt
.venv/bin/ruff check src/api && .venv/bin/python -m pytest src/api/tests

cd android && ./gradlew lint testDebugUnitTest          # Companion app (JDK 17, Android SDK)
```

The tests use a fake Ollama, so they download no models. See [CONTRIBUTING.md](CONTRIBUTING.md) for the project structure.

---

## 🤝 Contributing

We welcome contributions! See [CONTRIBUTING.md](CONTRIBUTING.md) for full details.

**Quick ways to help:**
- 🐛 [Report bugs](https://github.com/lekhanpro/termux-ai-stack/issues/new?template=bug_report.md)
- 💡 [Request features](https://github.com/lekhanpro/termux-ai-stack/issues/new?template=feature_request.md)
- 📱 Test on your device and [report](https://github.com/lekhanpro/termux-ai-stack/issues) model speeds and problems
- 📖 Improve documentation
- 🌍 Add translations for the installer output

---

## 🗺️ Roadmap

- [x] Core installer (Ollama + ChromaDB + FastAPI)
- [x] TUI dashboard
- [x] Android companion app
- [x] CLI
- [ ] Publish the CLI on npm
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
