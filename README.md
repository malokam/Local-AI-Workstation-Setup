# Local AI Workstation Setup

A single Bash script that bootstraps a fully-featured local AI workstation on a fresh **Pop!_OS** or **Ubuntu** machine — from bare OS to a running stack of Open WebUI, Qdrant, n8n, and LiteLLM in one command.

---

## What Gets Installed

### System Layer
- Full `apt` upgrade
- Dev/ops tools: `git`, `git-lfs`, `python3`, `pipx`, `vim`, `btop`, `nvtop`, `tmux`, `jq`, `ripgrep`, `fd-find`, `cmake`, `build-essential`, and more
- System76 NVIDIA driver (when available)
- Docker CE (from Docker's official repository)
- Steam (optional)

### Local AI Runtime
- **Ollama** — native install with a `systemd` override for model path and host binding
- **Starter models pulled automatically:**
  | Model | Purpose |
  |---|---|
  | `qwen3:14b` | General chat / reasoning |
  | `qwen2.5-coder:14b` | Code generation |
  | `deepseek-r1:14b` | Reasoning / chain-of-thought |
  | `gemma3:12b` | General chat |
  | `nomic-embed-text` | Embeddings (768-dim) |
  | `mxbai-embed-large` | Embeddings (large) |

> **Heads up:** Pulling all models downloads roughly 40–60 GB.

### Docker AI Stack (`~/ai-stack`)
| Service | URL | Purpose |
|---|---|---|
| Open WebUI | http://localhost:3000 | Chat UI for local models |
| Qdrant | http://localhost:6333/dashboard | Vector database |
| n8n | http://localhost:5678 | Workflow automation |
| LiteLLM | http://localhost:4000 | OpenAI-compatible proxy for Ollama |

Also generated:
- `docker-compose.yml`, `.env`, `.env.example`
- Per-service README files
- Sample n8n workflows
- A bootstrapped `local_docs` Qdrant collection (768-dim, Cosine)
- `rag-labs/` and `model-tests/` scaffold folders

### Desktop Apps (via Flatpak)
Brave, VS Code, Postman, Krita, Remmina, Remote Desktop Manager, Signal, VLC

### VS Code Extensions
GitHub Copilot, Copilot Chat, Cline, Continue, Python, Remote Containers, Docker, GitLab Workflow

---

## Requirements

- Pop!_OS or Ubuntu (22.04+ recommended)
- A desktop user account with `sudo` privileges
- Do **not** run directly as `root` unless you set `SETUP_USER=your_username`
- Internet connection (for apt packages, Docker, Ollama, Flatpaks, and model downloads)

---

## Quick Start

```bash
git clone https://github.com/YOUR_USERNAME/YOUR_REPO.git
cd YOUR_REPO
chmod +x setup_ai_workstation.sh
./setup_ai_workstation.sh
```

After the script finishes, **reboot or log out/in** so Docker group membership takes effect:

```bash
sudo reboot
```

---

## Usage Options

### Safer First Run (skip large downloads)
```bash
./setup_ai_workstation.sh --skip-models --skip-compose-up
```
Installs system dependencies and writes config files without pulling models or starting Docker services.

### AI Stack Only (no desktop apps)
```bash
./setup_ai_workstation.sh \
  --skip-flatpaks \
  --skip-vscode-extensions \
  --skip-cursor \
  --skip-steam
```

### Minimal Stack (Open WebUI + Qdrant only)
```bash
./setup_ai_workstation.sh --without-planned-stack
```
Skips n8n and LiteLLM.

### Pull Extra Ollama Models
```bash
EXTRA_OLLAMA_MODELS="llama3.1:8b mistral:7b" ./setup_ai_workstation.sh
```

### Custom Paths
```bash
# Keep the old /opt/projects/ai_stack layout
AI_STACK_DIR=/opt/projects/ai_stack ./setup_ai_workstation.sh

# Custom model storage location
OLLAMA_MODELS_DIR=/data/models ./setup_ai_workstation.sh
```

### Restrict Ollama to Localhost (untrusted network)
By default, Ollama binds to `0.0.0.0:11434` so Docker containers and LAN machines can reach it.
On an untrusted network, lock it down:
```bash
OLLAMA_HOST_BIND=127.0.0.1:11434 ./setup_ai_workstation.sh
```

### Install Cursor IDE
Place the Cursor `.deb` in `~/Downloads/` or point to it explicitly:
```bash
CURSOR_DEB=/path/to/cursor.deb ./setup_ai_workstation.sh
```

### Dry Run (preview commands without executing)
```bash
./setup_ai_workstation.sh --dry-run
```

---

## Key Defaults

| Variable | Default |
|---|---|
| `PROJECT_ROOT` | `/opt/projects` |
| `AI_STACK_DIR` | `~/ai-stack` |
| `OLLAMA_MODELS_DIR` | `/opt/projects/ollama_models` |
| `OLLAMA_HOST_BIND` | `0.0.0.0:11434` |
| `TIMEZONE` | `America/New_York` |

All can be overridden as environment variables before the script name.

---

## After Install — First Things to Try

1. Open **Open WebUI** at http://localhost:3000 and create the first admin account
2. Chat with `qwen3:14b` or `qwen2.5-coder:14b`
3. Open **n8n** at http://localhost:5678 and import a sample workflow from `~/ai-stack/n8n/workflows/`
4. Open the **Qdrant dashboard** at http://localhost:6333/dashboard and confirm `local_docs` exists
5. Test **LiteLLM**:
   ```bash
   curl http://localhost:4000/v1/models \
     -H "Authorization: Bearer sk-local-litellm-change-me"
   ```
6. Read `~/ai-stack/README.md` for the full local operating guide

---

## Daily Operations

```bash
cd ~/ai-stack

# Start all services
docker compose up -d

# Stop without deleting data
docker compose stop

# Restart one service
docker compose restart open-webui

# Watch logs
docker compose logs -f

# Update containers
docker compose pull && docker compose up -d

# Remove containers (data volumes preserved)
docker compose down
```

> ⚠️ `docker compose down -v` will **delete all service data**. Avoid unless intentional.

---

## Rerunning the Script

The script is designed to be safely rerunnable. It will:
- **Overwrite** generated `docker-compose.yml`, LiteLLM config, workflow examples, and README files
- **Preserve** `~/ai-stack/.env` so your API keys are not overwritten

---

## Security Notes

- Store all API keys in `~/ai-stack/.env` only — never commit this file
- Use manual triggers in n8n until you trust a workflow
- Be cautious exposing Ollama, n8n, LiteLLM, or Qdrant to other machines on your network
- Local models are good for private experiments, but they can still hallucinate

---

## Validation

After rebooting, verify everything is running:

```bash
nvidia-smi                          # Check GPU
ollama list                         # List downloaded models
curl http://localhost:11434/api/tags  # Ollama API

cd ~/ai-stack
docker compose ps                   # Check all containers
```
