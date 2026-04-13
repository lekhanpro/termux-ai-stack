# Contributing to termux-ai-stack

First off, thank you for considering contributing! termux-ai-stack is built for the global community of developers who code on Android phones — your help makes it better for everyone.

## 📋 Table of Contents

- [Code of Conduct](#code-of-conduct)
- [Getting Started](#getting-started)
- [Development Setup](#development-setup)
- [Project Structure](#project-structure)
- [How to Contribute](#how-to-contribute)
- [Style Guidelines](#style-guidelines)
- [Submitting a PR](#submitting-a-pr)

---

## Code of Conduct

This project follows the [Contributor Covenant Code of Conduct](CODE_OF_CONDUCT.md). By participating, you agree to uphold it.

---

## Getting Started

1. **Fork** the repository
2. **Clone** your fork:
   ```bash
   git clone https://github.com/YOUR_USERNAME/termux-ai-stack.git
   cd termux-ai-stack
   ```
3. **Install dependencies**:
   ```bash
   npm install              # Node.js CLI/TUI
   pip install -r src/api/requirements.txt  # Python API
   ```
4. **Create a branch**:
   ```bash
   git checkout -b feature/my-feature
   # or
   git checkout -b fix/bug-description
   ```

---

## Development Setup

### Node.js CLI (no Android device needed)
```bash
npm install
node src/cli.js --help       # Test CLI
node src/tui/dashboard.js    # Test TUI (opens terminal dashboard)
```

### Python API
```bash
cd src/api
pip install -r requirements.txt
uvicorn main:app --reload    # Starts at localhost:8000
```

### Installer Scripts (needs Termux or Linux)
```bash
bash -n installer/install.sh    # Syntax check without running
shellcheck installer/install.sh # Full lint (install shellcheck first)
```

### Android App
```bash
cd android
./gradlew assembleDebug      # Build debug APK
./gradlew lint               # Run Android lint
```

---

## Project Structure

```
termux-ai-stack/
├── installer/               # Shell installer scripts
│   ├── install.sh           # Main installer entry point
│   ├── uninstall.sh         # Uninstaller
│   ├── modules/             # Individual component installers
│   │   ├── setup-ollama.sh
│   │   ├── setup-chromadb.sh
│   │   ├── setup-api.sh
│   │   └── setup-dashboard.sh
│   └── utils/               # Shared utilities
│       ├── colors.sh        # Color/formatting helpers
│       └── checks.sh        # System requirement checks
├── src/
│   ├── cli.js               # Main CLI entry point (npx termux-ai-stack)
│   ├── lib/                 # Shared Node.js libraries
│   │   ├── config.js        # Configuration manager
│   │   ├── services.js      # Service start/stop/health
│   │   ├── system.js        # System information
│   │   ├── models.js        # Model management
│   │   └── doctor.js        # Diagnostics
│   ├── tui/                 # Terminal UI
│   │   ├── dashboard.js     # Main TUI dashboard
│   │   └── widgets.js       # Reusable TUI components
│   └── api/                 # Python FastAPI server
│       ├── main.py          # FastAPI app
│       ├── ollama_client.py # Ollama HTTP client
│       ├── vector_store.py  # ChromaDB wrapper
│       ├── middleware.py    # Custom middleware
│       ├── schemas.py       # Pydantic models
│       ├── config.py        # API configuration
│       └── stats.py         # Request statistics
├── android/                 # Android companion app
│   └── app/src/main/
│       ├── java/com/termuxaistack/
│       └── res/
├── .github/
│   ├── workflows/           # GitHub Actions
│   └── ISSUE_TEMPLATE/      # Issue templates
└── docs/                    # Additional documentation
```

---

## How to Contribute

### 🐛 Bug Reports
Use the [bug report template](.github/ISSUE_TEMPLATE/bug_report.md). Include:
- Your device model and Android version
- Exact error message (with `~/.termux-ai-stack/install.log` contents)
- Steps to reproduce

### 💡 Feature Requests
Use the [feature request template](.github/ISSUE_TEMPLATE/feature_request.md). Explain the use case — who benefits and how.

### 📱 Device Testing
Test on a new device and add it to [docs/SUPPORTED_DEVICES.md](docs/SUPPORTED_DEVICES.md). This is one of the most valuable contributions.

### 📖 Documentation
Fix typos, improve explanations, add examples. Documentation PRs are always welcome.

### 💻 Code Contributions
Look for issues labeled:
- `good first issue` — Great for newcomers
- `help wanted` — We'd love community help
- `bug` — Confirmed bugs needing fixes

---

## Style Guidelines

### Shell Scripts
- Follow [Google Shell Style Guide](https://google.github.io/styleguide/shellguide.html)
- Pass `shellcheck` with no warnings
- Use `#!/usr/bin/env bash` shebang
- Always quote variables: `"$var"` not `$var`
- Use `local` for function-scoped variables

### JavaScript (Node.js)
- CommonJS (`require`/`module.exports`) — not ESM
- 2-space indentation
- Single quotes for strings
- ESLint must pass: `npm run lint`
- Async/await over raw Promises

### Python (FastAPI)
- PEP 8 compliant
- Type hints on all function signatures
- Docstrings for all public functions
- `ruff` must pass: `ruff check src/api/`
- Pydantic models for all request/response data

### Kotlin (Android)
- Official Kotlin style guide
- Jetpack Compose for all new UI
- Material3 components only
- Android Lint must pass

---

## Submitting a PR

1. **Keep PRs focused** — one feature or fix per PR
2. **Write a clear description** — what, why, and how
3. **Test your changes** — on a real Termux environment if possible
4. **Update docs** — if you add a feature, document it
5. **Reference issues** — use "Fixes #123" in the PR description

### PR Checklist
- [ ] Tests pass (`npm test`, `ruff check`, `shellcheck`)
- [ ] Code follows style guidelines
- [ ] Documentation updated (if applicable)
- [ ] Tested on Android/Termux (if touching installer/API)
- [ ] PR description explains the change

---

## 💬 Need Help?

- Open a [Discussion](https://github.com/lekhanpro/termux-ai-stack/discussions)
- Check existing [Issues](https://github.com/lekhanpro/termux-ai-stack/issues)
- Tag `@lekhanpro` in your issue

Thank you for making termux-ai-stack better! 🚀
