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

This project follows the [Contributor Covenant Code of Conduct](https://www.contributor-covenant.org/version/2/1/code_of_conduct/). By participating, you agree to uphold it.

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
   npm ci                   # Node.js CLI/TUI (Node.js 22.13+)
   python3 -m venv .venv    # Python API (Python 3.11+)
   .venv/bin/pip install -r src/api/requirements-dev.txt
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
node src/cli.js --help       # Run the CLI
node src/cli.js dashboard    # Run the TUI
npm run lint
npm test                     # Uses a fake Ollama and a temporary home directory
```

### Python API
```bash
source .venv/bin/activate
bash src/api/startup.sh      # Starts at localhost:8000, reloads on changes
ruff check src/api
python -m pytest src/api/tests
```

### Installer Scripts (needs Termux or Linux)
```bash
shellcheck -x -P SCRIPTDIR -S warning installer/*.sh installer/*/*.sh
```

Run from a clone, `bash installer/install.sh` installs that clone. The `curl | bash` command always installs the `main` branch from GitHub.

### Android App
```bash
cd android
./gradlew assembleDebug      # Build debug APK
./gradlew lint testDebugUnitTest
```

---

## Project Structure

```
termux-ai-stack/
├── installer/               # Shell scripts
│   ├── install.sh           # Main installer entry point
│   ├── uninstall.sh         # Uninstaller
│   ├── service.sh           # Starts and stops the services
│   ├── modules/             # Individual component installers
│   │   ├── setup-ollama.sh
│   │   ├── setup-api.sh     # API server and ChromaDB
│   │   └── setup-dashboard.sh  # CLI and dashboard
│   └── utils/               # Shared utilities
│       ├── colors.sh        # Color/formatting helpers
│       ├── env.sh           # Termux detection, Ubuntu container
│       └── checks.sh        # System requirement checks
├── src/
│   ├── cli.js               # Main CLI entry point (npx termux-ai-stack)
│   ├── lib/                 # Shared Node.js libraries
│   │   ├── config.js        # Configuration manager
│   │   ├── services.js      # Service start/stop/health (through service.sh)
│   │   ├── logs.js          # Follows the service logs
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
│       ├── stats.py         # Request statistics
│       └── tests/           # pytest suite
├── test/                    # Node.js tests
├── android/                 # Android companion app
│   └── app/src/
│       ├── main/java/com/termuxaistack/
│       ├── main/res/
│       └── test/            # Unit tests
└── .github/
    ├── workflows/           # GitHub Actions
    └── ISSUE_TEMPLATE/      # Issue templates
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
Test on your device and open an issue with the model, RAM, Android version, and the speed that `ollama run <model> --verbose` prints. This is one of the most valuable contributions.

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
- [ ] Tests and linters pass (`npm test`, `pytest`, `ruff check`, `shellcheck`)
- [ ] Code follows style guidelines
- [ ] Documentation updated (if applicable)
- [ ] Tested on Android/Termux (if touching installer/API)
- [ ] PR description explains the change

---

## 💬 Need Help?

- Check existing [Issues](https://github.com/lekhanpro/termux-ai-stack/issues)
- [Open a new one](https://github.com/lekhanpro/termux-ai-stack/issues/new/choose) and tag `@lekhanpro`

Thank you for making termux-ai-stack better! 🚀
