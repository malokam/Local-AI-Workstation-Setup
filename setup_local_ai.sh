#!/usr/bin/env bash
set -Eeuo pipefail

# Mini Runbook: Local AI Workstation Installer
#
# Purpose
# -------
#
# This script is meant for a brand new Pop!_OS or Ubuntu machine. Run it from a
# normal desktop user account that has sudo privileges. Do not run it directly as
# root unless you also set SETUP_USER=your_desktop_username.
#
# What It Builds
# --------------
# System layer:
#   - Updates apt packages.
#   - Installs baseline dev/ops tools: curl, git, Python, pipx, vim, btop,
#     nvtop, build-essential, cmake, tmux, jq, ripgrep, fd-find, Flatpak, codecs.
#   - Installs System76 NVIDIA driver when available.
#   - Installs Steam when available.
#   - Installs Docker CE from Docker's official Ubuntu repository.
#   - Adds the desktop user to the docker group.
#
# Local AI runtime:
#   - Installs native Ollama.
#   - Stores Ollama models under /opt/projects/ollama_models by default.
#   - Sets an Ollama systemd override for OLLAMA_MODELS and OLLAMA_HOST.
#   - Pulls starter models:
#       qwen3:14b
#       qwen2.5-coder:14b
#       deepseek-r1:14b
#       gemma3:12b
#       nomic-embed-text
#       mxbai-embed-large
#
# AI stack folder:
#   - Creates ~/ai-stack by default.
#   - Writes docker-compose.yml for Open WebUI, Qdrant, n8n, and LiteLLM.
#   - Writes .env and .env.example.
#   - Creates README files for the stack and each major tool.
#   - Creates sample n8n workflows under ~/ai-stack/n8n/workflows.
#   - Creates a starter Qdrant collection named local_docs.
#
# Desktop/dev apps:
#   - Installs Flatpak apps from the saved inventory:
#       Brave, Remote Desktop Manager, Postman, VS Code, Krita, Remmina,
#       Signal Desktop, VLC.
#   - Installs VS Code extensions when the code command is available.
#   - Installs Cursor only if a local .deb is present or CURSOR_DEB is set.
#
# Important Defaults
# ------------------
# PROJECT_ROOT=/opt/projects
# AI_STACK_DIR=~/ai-stack
# OLLAMA_MODELS_DIR=/opt/projects/ollama_models
# OLLAMA_HOST_BIND=0.0.0.0:11434
#
# OLLAMA_HOST_BIND is open to the LAN by default so Docker containers and other
# machines can reach Ollama. If this workstation is on an untrusted network, use:
#   OLLAMA_HOST_BIND=127.0.0.1:11434 ./setup_ai_workstation.sh
#
# First Full Install
# ------------------
#   cd /path/to/local_setup
#   ./setup_ai_workstation.sh
#
# What happens:
#   - Performs apt update/full-upgrade.
#   - Installs packages, Docker CE, Ollama, Flatpaks, and VS Code extensions.
#   - Pulls Ollama models. This can take a long time and many GB of disk space.
#   - Starts the Docker stack.
#   - Creates Qdrant collection local_docs.
#
# Safer First Test Run
# --------------------
#   ./setup_ai_workstation.sh --skip-models --skip-compose-up
#
# What happens:
#   - Installs system dependencies and writes config files.
#   - Does not pull large models.
#   - Does not start Docker services.
#   - Good for checking a fresh install before long downloads.
#
# AI Stack Only, No Desktop Extras
# --------------------------------
#   ./setup_ai_workstation.sh \
#     --skip-flatpaks \
#     --skip-vscode-extensions \
#     --skip-cursor \
#     --skip-steam
#
# What happens:
#   - Builds the local AI backend and docs.
#   - Skips user-facing desktop app installs.
#
# Keep The Old /opt/projects/ai_stack Layout
# ------------------------------------------
#   AI_STACK_DIR=/opt/projects/ai_stack ./setup_ai_workstation.sh
#
# What happens:
#   - Uses the original ai_stack location instead of ~/ai-stack.
#
# Add Extra Ollama Models
# -----------------------
#   EXTRA_OLLAMA_MODELS="gpt-oss:20b llama3.1:8b" ./setup_ai_workstation.sh
#
# What happens:
#   - Pulls the default model list plus the extra models.
#
# Skip n8n And LiteLLM
# --------------------
#   ./setup_ai_workstation.sh --without-planned-stack
#
# What happens:
#   - Creates and starts only Open WebUI and Qdrant.
#   - Still writes general stack documentation.
#
# Resume Or Rerun
# ---------------
# The script is intended to be rerunnable. It overwrites generated compose,
# LiteLLM config, workflow examples, and README files. It preserves an existing
# ~/ai-stack/.env so local API keys are not overwritten.
#
# After Install
# -------------
# Reboot or log out/in so Docker group membership applies:
#   sudo reboot
#
# Check GPU and Ollama:
#   nvidia-smi
#   ollama list
#   curl http://localhost:11434/api/tags
#
# Check Docker services:
#   cd ~/ai-stack
#   docker compose ps
#
# Open local tools:
#   Open WebUI: http://localhost:3000
#   Qdrant:     http://localhost:6333/dashboard
#   n8n:        http://localhost:5678
#   LiteLLM:    http://localhost:4000
#
# Daily Operations
# ----------------
# Start all services:
#   cd ~/ai-stack && docker compose up -d
#
# Stop services without deleting data:
#   cd ~/ai-stack && docker compose stop
#
# Restart one service:
#   cd ~/ai-stack && docker compose restart open-webui
#   cd ~/ai-stack && docker compose restart qdrant
#   cd ~/ai-stack && docker compose restart n8n
#   cd ~/ai-stack && docker compose restart litellm
#
# Watch logs:
#   cd ~/ai-stack && docker compose logs -f
#   cd ~/ai-stack && docker compose logs -f litellm
#
# Update containers:
#   cd ~/ai-stack && docker compose pull && docker compose up -d
#
# Remove containers but keep data volumes:
#   cd ~/ai-stack && docker compose down
#
# Avoid this unless you intentionally want to delete service data:
#   docker compose down -v
#
# First Things To Try
# -------------------
# 1. Open Open WebUI and create the first local admin account.
# 2. Chat with qwen3:14b or qwen2.5-coder:14b.
# 3. Open n8n and import one sample workflow from ~/ai-stack/n8n/workflows.
# 4. Open Qdrant dashboard and confirm local_docs exists.
# 5. Test LiteLLM:
#      curl http://localhost:4000/v1/models \
#        -H "Authorization: Bearer sk-local-litellm-change-me"
# 6. Read ~/ai-stack/README.md for the full local operating guide.
#
# Safety Notes
# ------------
# - Keep API keys in ~/ai-stack/.env only.
# - Do not publish .env, workflow files with secrets, or private prompts.
# - Use manual triggers in n8n until you trust a workflow.
# - Be careful exposing Ollama, n8n, LiteLLM, or Qdrant to other machines.
# - Local models are good for private experiments, but they can still be wrong.

PROJECT_ROOT="${PROJECT_ROOT:-/opt/projects}"
AI_STACK_DIR="${AI_STACK_DIR:-}"
OLLAMA_MODELS_DIR="${OLLAMA_MODELS_DIR:-${PROJECT_ROOT}/ollama_models}"
OLLAMA_HOST_BIND="${OLLAMA_HOST_BIND:-0.0.0.0:11434}"
TIMEZONE="${TIMEZONE:-America/New_York}"

DO_FULL_UPGRADE="${DO_FULL_UPGRADE:-1}"
INSTALL_NVIDIA="${INSTALL_NVIDIA:-1}"
INSTALL_STEAM="${INSTALL_STEAM:-1}"
INSTALL_CURSOR="${INSTALL_CURSOR:-1}"
INSTALL_FLATPAKS="${INSTALL_FLATPAKS:-1}"
INSTALL_VSCODE_EXTENSIONS="${INSTALL_VSCODE_EXTENSIONS:-1}"
PULL_MODELS="${PULL_MODELS:-1}"
START_DOCKER_STACK="${START_DOCKER_STACK:-1}"
WITH_PLANNED_STACK="${WITH_PLANNED_STACK:-1}"
DRY_RUN=0

BASE_APT_PACKAGES=(
  curl
  wget
  git
  git-lfs
  unzip
  htop
  nvtop
  btop
  vim
  python3
  python3-pip
  python3-venv
  pipx
  build-essential
  cmake
  pkg-config
  tmux
  jq
  ripgrep
  fd-find
  ca-certificates
  gnupg
  lsb-release
  software-properties-common
  flatpak
  ubuntu-restricted-extras
  gstreamer1.0-plugins-bad
)

FLATPAK_APPS=(
  com.brave.Browser
  com.devolutions.remotedesktopmanager
  com.getpostman.Postman
  com.visualstudio.code
  org.kde.krita
  org.remmina.Remmina
  org.signal.Signal
  org.videolan.VLC
)

VSCODE_EXTENSIONS=(
  GitHub.copilot
  GitHub.copilot-chat
  saoudrizwan.claude-dev
  Continue.continue
  ms-python.python
  ms-vscode-remote.remote-containers
  ms-azuretools.vscode-docker
  GitLab.gitlab-workflow
)

OLLAMA_MODELS=(
  qwen3:14b
  qwen2.5-coder:14b
  deepseek-r1:14b
  gemma3:12b
  nomic-embed-text
  mxbai-embed-large
)

usage() {
  cat <<USAGE
Usage: $0 [options]

Recreates the current AI workstation baseline:
  - Pop!_OS/Ubuntu apt updates and dev utilities
  - official Docker CE and Compose plugin
  - native Ollama with models stored in ${OLLAMA_MODELS_DIR}
  - suggested AI stack folder at ${AI_STACK_DIR:-~/ai-stack}
  - Open WebUI at http://localhost:3000
  - Qdrant at http://localhost:6333/dashboard
  - n8n at http://localhost:5678 with sample workflows
  - LiteLLM at http://localhost:4000 with local Ollama routing
  - Flatpak desktop apps from the saved inventory
  - VS Code AI/dev extensions when VS Code is available

Options:
  --skip-upgrade              Run apt update, but skip apt full-upgrade
  --skip-nvidia               Do not install system76-driver-nvidia
  --skip-steam                Do not install steam-installer
  --skip-cursor               Do not try to install Cursor from a local .deb
  --skip-flatpaks             Do not install Flatpak apps
  --skip-vscode-extensions    Do not install VS Code extensions
  --skip-models               Do not pull Ollama models
  --skip-compose-up           Write compose files, but do not start containers
  --without-planned-stack     Do not create/start n8n and LiteLLM
  --with-planned-stack        Compatibility alias; n8n/LiteLLM are on by default
  --dry-run                   Print high-level actions without changing system
  -h, --help                  Show this help

Environment overrides:
  PROJECT_ROOT=/opt/projects
  AI_STACK_DIR=~/ai-stack
  OLLAMA_MODELS_DIR=/opt/projects/ollama_models
  OLLAMA_HOST_BIND=0.0.0.0:11434
  EXTRA_OLLAMA_MODELS="gpt-oss:20b"
  CURSOR_DEB=/path/to/cursor_amd64.deb
USAGE
}

log() {
  printf '\n[%s] %s\n' "$(date '+%H:%M:%S')" "$*"
}

warn() {
  printf '\n[WARN] %s\n' "$*" >&2
}

die() {
  printf '\n[ERROR] %s\n' "$*" >&2
  exit 1
}

run() {
  printf '+'
  for arg in "$@"; do
    printf ' %q' "$arg"
  done
  printf '\n'

  if [[ "${DRY_RUN}" == "0" ]]; then
    "$@"
  fi
}

sudo_run() {
  if [[ "${DRY_RUN}" == "1" ]]; then
    printf '+ sudo'
    for arg in "$@"; do
      printf ' %q' "$arg"
    done
    printf '\n'
  else
    sudo "$@"
  fi
}

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

apt_has_package() {
  apt-cache show "$1" >/dev/null 2>&1
}

write_file() {
  local path="$1"
  local content="$2"

  if [[ "${DRY_RUN}" == "1" ]]; then
    printf '+ write %s\n' "${path}"
    return
  fi

  mkdir -p "$(dirname "${path}")"
  printf '%s\n' "${content}" >"${path}"
}

write_file_if_missing() {
  local path="$1"
  local content="$2"

  if [[ -e "${path}" ]]; then
    return
  fi

  write_file "${path}" "${content}"
}

as_target_user() {
  if [[ "$(id -un)" == "${TARGET_USER}" ]]; then
    "$@"
  else
    sudo -u "${TARGET_USER}" -H "$@"
  fi
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --skip-upgrade)
        DO_FULL_UPGRADE=0
        ;;
      --skip-nvidia)
        INSTALL_NVIDIA=0
        ;;
      --skip-steam)
        INSTALL_STEAM=0
        ;;
      --skip-cursor)
        INSTALL_CURSOR=0
        ;;
      --skip-flatpaks)
        INSTALL_FLATPAKS=0
        ;;
      --skip-vscode-extensions)
        INSTALL_VSCODE_EXTENSIONS=0
        ;;
      --skip-models)
        PULL_MODELS=0
        ;;
      --skip-compose-up)
        START_DOCKER_STACK=0
        ;;
      --with-planned-stack)
        WITH_PLANNED_STACK=1
        ;;
      --without-planned-stack)
        WITH_PLANNED_STACK=0
        ;;
      --dry-run)
        DRY_RUN=1
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "Unknown option: $1"
        ;;
    esac
    shift
  done
}

detect_target_user() {
  TARGET_USER="${SETUP_USER:-${SUDO_USER:-$(id -un)}}"
  if [[ "${TARGET_USER}" == "root" ]]; then
    die "Run this as your normal desktop user, or set SETUP_USER=your_username."
  fi

  TARGET_GROUP="$(id -gn "${TARGET_USER}")"
  TARGET_HOME="$(getent passwd "${TARGET_USER}" | cut -d: -f6)"
  [[ -n "${TARGET_HOME}" ]] || die "Could not determine home directory for ${TARGET_USER}."
  AI_STACK_DIR="${AI_STACK_DIR:-${TARGET_HOME}/ai-stack}"
}

preflight() {
  [[ -r /etc/os-release ]] || die "This script expects a Linux system with /etc/os-release."
  . /etc/os-release

  case "${ID_LIKE:-}${ID:-}" in
    *ubuntu*|*debian*|*pop*)
      ;;
    *)
      warn "This was built for Pop!_OS/Ubuntu. Continuing because apt may still be available."
      ;;
  esac

  have_cmd apt || die "apt was not found. Use this script on Pop!_OS or Ubuntu."
  have_cmd sudo || die "sudo was not found."

  if [[ "${DRY_RUN}" == "0" ]]; then
    sudo -v
  fi
}

apt_update_and_packages() {
  log "Updating apt and installing baseline packages"

  sudo_run apt update

  if [[ "${DO_FULL_UPGRADE}" == "1" ]]; then
    sudo_run apt full-upgrade -y
  fi

  if [[ "${DRY_RUN}" == "0" ]] && have_cmd debconf-set-selections; then
    printf 'ttf-mscorefonts-installer msttcorefonts/accepted-mscorefonts-eula select true\n' |
      sudo debconf-set-selections || true
  fi

  sudo_run env DEBIAN_FRONTEND=noninteractive apt install -y "${BASE_APT_PACKAGES[@]}"

  if [[ "${INSTALL_NVIDIA}" == "1" ]]; then
    if apt_has_package system76-driver-nvidia; then
      log "Installing System76 NVIDIA driver package"
      sudo_run apt install -y system76-driver-nvidia
    else
      warn "system76-driver-nvidia is not available from configured apt repositories; skipping."
    fi
  fi

  if [[ "${INSTALL_STEAM}" == "1" ]]; then
    if apt_has_package steam-installer; then
      log "Installing Steam launcher package from Pop!_OS/Ubuntu repos"
      sudo_run dpkg --add-architecture i386
      sudo_run apt update
      sudo_run env DEBIAN_FRONTEND=noninteractive apt install -y steam-installer
    else
      warn "steam-installer is not available from configured apt repositories; skipping."
    fi
  fi
}

install_docker_ce() {
  log "Installing Docker CE from Docker's official Ubuntu repository"

  sudo_run apt remove -y docker docker-engine docker.io containerd runc docker-compose docker-compose-v2 podman-docker || true
  sudo_run install -m 0755 -d /etc/apt/keyrings

  if [[ "${DRY_RUN}" == "0" ]]; then
    sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    sudo chmod a+r /etc/apt/keyrings/docker.asc
  else
    printf '+ sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc\n'
    printf '+ sudo chmod a+r /etc/apt/keyrings/docker.asc\n'
  fi

  local ubuntu_codename
  ubuntu_codename="$(
    . /etc/os-release
    printf '%s' "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}"
  )"
  [[ -n "${ubuntu_codename}" ]] || die "Could not determine Ubuntu codename for Docker repository."

  local arch
  arch="$(dpkg --print-architecture)"

  if [[ "${DRY_RUN}" == "0" ]]; then
    printf 'deb [arch=%s signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu %s stable\n' \
      "${arch}" "${ubuntu_codename}" |
      sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
  else
    printf '+ write /etc/apt/sources.list.d/docker.list for %s/%s\n' "${arch}" "${ubuntu_codename}"
  fi

  sudo_run apt update
  sudo_run apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

  if have_cmd systemctl; then
    sudo_run systemctl enable docker
    sudo_run systemctl start docker
  else
    warn "systemctl not found; Docker service may need to be started manually."
  fi

  sudo_run usermod -aG docker "${TARGET_USER}"
}

create_project_layout() {
  log "Creating /opt/projects-style workspace layout"

  sudo_run install -d -m 0755 -o "${TARGET_USER}" -g "${TARGET_GROUP}" "${PROJECT_ROOT}"

  if [[ "${DRY_RUN}" == "0" ]]; then
    as_target_user mkdir -p \
      "${AI_STACK_DIR}" \
      "${AI_STACK_DIR}/open-webui" \
      "${AI_STACK_DIR}/qdrant" \
      "${AI_STACK_DIR}/n8n/workflows" \
      "${AI_STACK_DIR}/litellm" \
      "${AI_STACK_DIR}/rag-labs/docs" \
      "${AI_STACK_DIR}/rag-labs/scripts" \
      "${AI_STACK_DIR}/rag-labs/indexes" \
      "${AI_STACK_DIR}/model-tests/prompts" \
      "${AI_STACK_DIR}/model-tests/results" \
      "${AI_STACK_DIR}/agents/cline-test-repos" \
      "${AI_STACK_DIR}/agents/n8n-workflows" \
      "${OLLAMA_MODELS_DIR}"
  else
    printf '+ create AI stack directories under %s\n' "${AI_STACK_DIR}"
  fi
}

install_ollama() {
  log "Installing and configuring native Ollama"

  if ! have_cmd ollama; then
    if [[ "${DRY_RUN}" == "0" ]]; then
      curl -fsSL https://ollama.com/install.sh | sh
    else
      printf '+ curl -fsSL https://ollama.com/install.sh | sh\n'
    fi
  else
    log "Ollama is already installed"
  fi

  if id ollama >/dev/null 2>&1; then
    sudo_run install -d -m 0755 -o ollama -g ollama "${OLLAMA_MODELS_DIR}"
  else
    warn "The ollama user does not exist yet; model directory ownership will be retried after service install."
    sudo_run install -d -m 0755 "${OLLAMA_MODELS_DIR}"
  fi

  if have_cmd systemctl; then
    sudo_run install -d -m 0755 /etc/systemd/system/ollama.service.d

    if [[ "${DRY_RUN}" == "0" ]]; then
      sudo tee /etc/systemd/system/ollama.service.d/override.conf >/dev/null <<EOF
[Service]
Environment="OLLAMA_MODELS=${OLLAMA_MODELS_DIR}"
Environment="OLLAMA_HOST=${OLLAMA_HOST_BIND}"
EOF
    else
      printf '+ write /etc/systemd/system/ollama.service.d/override.conf\n'
    fi

    if id ollama >/dev/null 2>&1; then
      sudo_run chown -R ollama:ollama "${OLLAMA_MODELS_DIR}"
    fi

    sudo_run systemctl daemon-reload
    sudo_run systemctl enable ollama
    sudo_run systemctl restart ollama
  else
    warn "systemctl not found; start Ollama manually after install."
  fi
}

wait_for_ollama() {
  [[ "${DRY_RUN}" == "0" ]] || return 0
  have_cmd curl || return 0

  log "Waiting for Ollama API"
  for _ in $(seq 1 45); do
    if curl -fsS http://127.0.0.1:11434/api/tags >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done

  warn "Ollama did not answer on http://127.0.0.1:11434. Model pulls may fail."
}

pull_ollama_models() {
  [[ "${PULL_MODELS}" == "1" ]] || {
    log "Skipping Ollama model pulls"
    return
  }

  if ! have_cmd ollama; then
    warn "ollama command not found; skipping model pulls."
    return
  fi

  wait_for_ollama

  local models=("${OLLAMA_MODELS[@]}")
  if [[ -n "${EXTRA_OLLAMA_MODELS:-}" ]]; then
    read -r -a extra_models <<<"${EXTRA_OLLAMA_MODELS}"
    models+=("${extra_models[@]}")
  fi

  log "Pulling Ollama starter models"
  for model in "${models[@]}"; do
    if [[ "${DRY_RUN}" == "1" ]]; then
      printf '+ ollama pull %s\n' "${model}"
    else
      ollama pull "${model}"
    fi
  done
}

write_compose_files() {
  log "Writing root Docker Compose file"

  write_file_if_missing "${AI_STACK_DIR}/.env" 'TIMEZONE=America/New_York
LITELLM_MASTER_KEY=sk-local-litellm-change-me
OPENAI_API_KEY=
GEMINI_API_KEY='

  write_file "${AI_STACK_DIR}/.env.example" 'TIMEZONE=America/New_York
LITELLM_MASTER_KEY=sk-local-litellm-change-me
OPENAI_API_KEY=
GEMINI_API_KEY='

  if [[ "${WITH_PLANNED_STACK}" == "1" ]]; then
    write_file "${AI_STACK_DIR}/docker-compose.yml" 'services:
  open-webui:
    image: ghcr.io/open-webui/open-webui:main
    container_name: open-webui
    restart: unless-stopped
    ports:
      - "3000:8080"
    volumes:
      - open-webui:/app/backend/data
    environment:
      - OLLAMA_BASE_URL=http://host.docker.internal:11434
      - OPENAI_API_BASE_URL=http://litellm:4000/v1
      - OPENAI_API_KEY=${LITELLM_MASTER_KEY:-sk-local-litellm-change-me}
    extra_hosts:
      - "host.docker.internal:host-gateway"
    depends_on:
      - litellm

  qdrant:
    image: qdrant/qdrant:latest
    container_name: qdrant
    restart: unless-stopped
    ports:
      - "6333:6333"
      - "6334:6334"
    volumes:
      - qdrant_storage:/qdrant/storage

  n8n:
    image: docker.n8n.io/n8nio/n8n:latest
    container_name: n8n
    restart: unless-stopped
    ports:
      - "5678:5678"
    volumes:
      - n8n_data:/home/node/.n8n
      - ./n8n/workflows:/workflows:ro
    environment:
      - TZ=${TIMEZONE:-America/New_York}
      - GENERIC_TIMEZONE=${TIMEZONE:-America/New_York}
      - N8N_HOST=localhost
      - N8N_PORT=5678
      - N8N_PROTOCOL=http
      - N8N_DIAGNOSTICS_ENABLED=false
      - N8N_PERSONALIZATION_ENABLED=false
      - LITELLM_MASTER_KEY=${LITELLM_MASTER_KEY:-sk-local-litellm-change-me}
    extra_hosts:
      - "host.docker.internal:host-gateway"
    depends_on:
      - litellm
      - qdrant

  litellm:
    image: ghcr.io/berriai/litellm:main-latest
    container_name: litellm
    restart: unless-stopped
    ports:
      - "4000:4000"
    volumes:
      - ./litellm/config.yaml:/app/config.yaml:ro
    environment:
      - LITELLM_MASTER_KEY=${LITELLM_MASTER_KEY:-sk-local-litellm-change-me}
      - OPENAI_API_KEY=${OPENAI_API_KEY:-}
      - GEMINI_API_KEY=${GEMINI_API_KEY:-}
    command: ["--config", "/app/config.yaml", "--port", "4000", "--host", "0.0.0.0"]
    extra_hosts:
      - "host.docker.internal:host-gateway"

volumes:
  open-webui:
  qdrant_storage:
  n8n_data:'
  else
    write_file "${AI_STACK_DIR}/docker-compose.yml" 'services:
  open-webui:
    image: ghcr.io/open-webui/open-webui:main
    container_name: open-webui
    restart: unless-stopped
    ports:
      - "3000:8080"
    volumes:
      - open-webui:/app/backend/data
    environment:
      - OLLAMA_BASE_URL=http://host.docker.internal:11434
    extra_hosts:
      - "host.docker.internal:host-gateway"

  qdrant:
    image: qdrant/qdrant:latest
    container_name: qdrant
    restart: unless-stopped
    ports:
      - "6333:6333"
      - "6334:6334"
    volumes:
      - qdrant_storage:/qdrant/storage

volumes:
  open-webui:
  qdrant_storage:'
  fi
}

write_planned_stack_files() {
  [[ "${WITH_PLANNED_STACK}" == "1" ]] || return

  log "Writing LiteLLM config and n8n sample workflows"

  write_file "${AI_STACK_DIR}/litellm/config.yaml" 'model_list:
  - model_name: qwen3-local
    litellm_params:
      model: ollama/qwen3:14b
      api_base: http://host.docker.internal:11434
  - model_name: qwen-coder-local
    litellm_params:
      model: ollama/qwen2.5-coder:14b
      api_base: http://host.docker.internal:11434
  - model_name: deepseek-r1-local
    litellm_params:
      model: ollama/deepseek-r1:14b
      api_base: http://host.docker.internal:11434
  - model_name: gemma3-local
    litellm_params:
      model: ollama/gemma3:12b
      api_base: http://host.docker.internal:11434
  - model_name: nomic-embed-local
    litellm_params:
      model: ollama/nomic-embed-text
      api_base: http://host.docker.internal:11434

general_settings:
  master_key: os.environ/LITELLM_MASTER_KEY

# Add cloud models here later after setting OPENAI_API_KEY or GEMINI_API_KEY
# in ~/ai-stack/.env. Keep keys in .env, not in this file.'

  write_file "${AI_STACK_DIR}/n8n/workflows/01_ollama_local_prompt.json" '{
  "name": "Sample - Ask Local Ollama",
  "nodes": [
    {
      "parameters": {},
      "id": "manual-trigger",
      "name": "Manual Trigger",
      "type": "n8n-nodes-base.manualTrigger",
      "typeVersion": 1,
      "position": [0, 0]
    },
    {
      "parameters": {
        "method": "POST",
        "url": "http://host.docker.internal:11434/api/generate",
        "sendBody": true,
        "specifyBody": "json",
        "jsonBody": "={\"model\":\"qwen3:14b\",\"prompt\":\"In one short paragraph, explain what this local AI workstation can do.\",\"stream\":false}",
        "options": {}
      },
      "id": "ask-ollama",
      "name": "Ask Ollama",
      "type": "n8n-nodes-base.httpRequest",
      "typeVersion": 4.2,
      "position": [260, 0]
    }
  ],
  "connections": {
    "Manual Trigger": {
      "main": [
        [
          {
            "node": "Ask Ollama",
            "type": "main",
            "index": 0
          }
        ]
      ]
    }
  },
  "pinData": {},
  "settings": {
    "executionOrder": "v1"
  }
}'

  write_file "${AI_STACK_DIR}/n8n/workflows/02_qdrant_collections.json" '{
  "name": "Sample - List Qdrant Collections",
  "nodes": [
    {
      "parameters": {},
      "id": "manual-trigger",
      "name": "Manual Trigger",
      "type": "n8n-nodes-base.manualTrigger",
      "typeVersion": 1,
      "position": [0, 0]
    },
    {
      "parameters": {
        "url": "http://qdrant:6333/collections",
        "options": {}
      },
      "id": "list-qdrant",
      "name": "List Qdrant Collections",
      "type": "n8n-nodes-base.httpRequest",
      "typeVersion": 4.2,
      "position": [260, 0]
    }
  ],
  "connections": {
    "Manual Trigger": {
      "main": [
        [
          {
            "node": "List Qdrant Collections",
            "type": "main",
            "index": 0
          }
        ]
      ]
    }
  },
  "pinData": {},
  "settings": {
    "executionOrder": "v1"
  }
}'

  write_file "${AI_STACK_DIR}/n8n/workflows/03_litellm_chat_completion.json" '{
  "name": "Sample - Call LiteLLM Gateway",
  "nodes": [
    {
      "parameters": {},
      "id": "manual-trigger",
      "name": "Manual Trigger",
      "type": "n8n-nodes-base.manualTrigger",
      "typeVersion": 1,
      "position": [0, 0]
    },
    {
      "parameters": {
        "method": "POST",
        "url": "http://litellm:4000/v1/chat/completions",
        "sendHeaders": true,
        "headerParameters": {
          "parameters": [
            {
              "name": "Authorization",
              "value": "=Bearer {{$env.LITELLM_MASTER_KEY || \"sk-local-litellm-change-me\"}}"
            },
            {
              "name": "Content-Type",
              "value": "application/json"
            }
          ]
        },
        "sendBody": true,
        "specifyBody": "json",
        "jsonBody": "={\"model\":\"qwen3-local\",\"messages\":[{\"role\":\"user\",\"content\":\"Give me three safe first experiments for this local AI stack.\"}]}",
        "options": {}
      },
      "id": "call-litellm",
      "name": "Call LiteLLM",
      "type": "n8n-nodes-base.httpRequest",
      "typeVersion": 4.2,
      "position": [260, 0]
    }
  ],
  "connections": {
    "Manual Trigger": {
      "main": [
        [
          {
            "node": "Call LiteLLM",
            "type": "main",
            "index": 0
          }
        ]
      ]
    }
  },
  "pinData": {},
  "settings": {
    "executionOrder": "v1"
  }
}'
}

write_stack_readmes() {
  log "Writing AI stack README files and starter lab notes"

  write_file "${AI_STACK_DIR}/README.md" '# Local AI Stack

This folder is the operating home for the local AI workstation.

## What This Stack Gives You

- Ollama runs natively on the host and serves local models on `http://localhost:11434`.
- Open WebUI runs in Docker and gives you a private ChatGPT-style interface at `http://localhost:3000`.
- Qdrant runs in Docker and gives you a vector database for RAG experiments at `http://localhost:6333/dashboard`.
- The installer creates a starter Qdrant collection named `local_docs` for 768-dimension embeddings such as `nomic-embed-text`.
- n8n runs in Docker and gives you workflow automation at `http://localhost:5678`.
- LiteLLM runs in Docker and gives you one OpenAI-compatible gateway at `http://localhost:4000`.

## Folder Map

```text
~/ai-stack/
  docker-compose.yml        Main Docker Compose file for Open WebUI, Qdrant, n8n, and LiteLLM
  .env                      Local runtime settings and API keys; do not publish this
  .env.example              Safe example environment file
  open-webui/               Notes for Open WebUI usage
  qdrant/                   Qdrant notes and setup examples
  n8n/                      n8n notes and importable sample workflows
  litellm/                  LiteLLM config and notes
  rag-labs/                 Place to learn document ingestion, chunking, embeddings, and retrieval
  model-tests/              Prompts and results for comparing local models
  agents/                   Scratch area for Cline, Continue, and n8n workflow experiments
```

## Start, Stop, Restart

Run these from this folder:

```bash
cd ~/ai-stack
docker compose up -d
docker compose ps
docker compose logs -f
```

Stop without deleting data:

```bash
docker compose stop
```

Start stopped services:

```bash
docker compose start
```

Restart one service:

```bash
docker compose restart open-webui
docker compose restart qdrant
docker compose restart n8n
docker compose restart litellm
```

Update container images:

```bash
docker compose pull
docker compose up -d
```

Remove containers but keep named volumes:

```bash
docker compose down
```

Avoid `docker compose down -v` unless you intentionally want to delete Open WebUI, Qdrant, and n8n data volumes.

## Where To Start After Install

1. Reboot or log out and back in so your user gets Docker group membership.
2. Confirm the GPU works:

```bash
nvidia-smi
```

3. Confirm Ollama works:

```bash
ollama list
curl http://localhost:11434/api/tags
```

4. Open Open WebUI at `http://localhost:3000` and create the first local admin account.
5. Open n8n at `http://localhost:5678`, create the first owner account, and import the sample workflows from `~/ai-stack/n8n/workflows`.
6. Open Qdrant at `http://localhost:6333/dashboard`.
7. Test LiteLLM:

```bash
curl http://localhost:4000/v1/models \
  -H "Authorization: Bearer sk-local-litellm-change-me"
```

If you changed `LITELLM_MASTER_KEY` in `.env`, use that value instead.

## How The Tools Connect

Open WebUI connects to native Ollama through `http://host.docker.internal:11434`.

Open WebUI can also connect to LiteLLM as an OpenAI-compatible provider:

- Base URL: `http://litellm:4000/v1` from inside Docker
- Base URL: `http://localhost:4000/v1` from your browser or host tools
- API key: value of `LITELLM_MASTER_KEY` in `.env`

n8n connects to:

- Ollama at `http://host.docker.internal:11434`
- LiteLLM at `http://litellm:4000/v1`
- Qdrant at `http://qdrant:6333`

Qdrant stores vectors. It does not create useful RAG behavior by itself; you still need an ingestion tool or script to split documents, create embeddings, store vectors, and retrieve matching chunks.
The installer creates the first collection, `local_docs`, so you have a known target for early RAG experiments.

## API Keys

Local Ollama models do not require API keys.

Put cloud provider API keys in `~/ai-stack/.env`, not in workflow JSON, prompts, or README files:

```bash
OPENAI_API_KEY=...
GEMINI_API_KEY=...
LITELLM_MASTER_KEY=choose-a-local-secret
```

After changing `.env`, restart LiteLLM and any service that should see the new values:

```bash
docker compose restart litellm n8n open-webui
```
'

  write_file "${AI_STACK_DIR}/open-webui/README.md" '# Open WebUI

Open WebUI is the local chat interface for this workstation.

## URL

`http://localhost:3000`

## Primary Uses

- Chat with local Ollama models.
- Upload documents and try built-in knowledge/RAG features.
- Compare local models in one browser UI.
- Optionally connect to LiteLLM to route requests through one gateway.

## Local Ollama Connection

The compose file sets:

```text
OLLAMA_BASE_URL=http://host.docker.internal:11434
```

That lets the Docker container reach native Ollama running on the host.

## LiteLLM Connection

The compose file also exposes LiteLLM as an OpenAI-compatible endpoint:

```text
OPENAI_API_BASE_URL=http://litellm:4000/v1
OPENAI_API_KEY=<LITELLM_MASTER_KEY from ~/ai-stack/.env>
```

If you manage providers manually in the Open WebUI settings, use:

```text
Base URL from host/browser: http://localhost:4000/v1
Base URL from another Docker service: http://litellm:4000/v1
API key: value of LITELLM_MASTER_KEY
```

## First Models To Try

- `qwen3:14b` for general local assistant work.
- `qwen2.5-coder:14b` for coding.
- `deepseek-r1:14b` for reasoning tests.
- `gemma3:12b` for long-context and multimodal experiments.
- `nomic-embed-text` for embedding/RAG experiments.
'

  write_file "${AI_STACK_DIR}/litellm/README.md" '# LiteLLM

LiteLLM is a model gateway. It gives local tools one OpenAI-compatible API even when the real backend is Ollama, OpenAI, Gemini, or another provider.

## URL

Host URL:

```text
http://localhost:4000/v1
```

Docker-internal URL:

```text
http://litellm:4000/v1
```

## Why Use It

- Keep provider settings in one place.
- Give Open WebUI, n8n, scripts, and agents the same API shape.
- Route local/private work to Ollama.
- Add cloud models later without reconfiguring every tool.

## Local Models Configured

The installer writes `~/ai-stack/litellm/config.yaml` with these local routes:

```text
qwen3-local        -> ollama/qwen3:14b
qwen-coder-local  -> ollama/qwen2.5-coder:14b
deepseek-r1-local -> ollama/deepseek-r1:14b
gemma3-local      -> ollama/gemma3:12b
nomic-embed-local -> ollama/nomic-embed-text
```

## Test From The Host

```bash
cd ~/ai-stack
docker compose up -d litellm

curl http://localhost:4000/v1/chat/completions \
  -H "Authorization: Bearer sk-local-litellm-change-me" \
  -H "Content-Type: application/json" \
  -d "{\"model\":\"qwen3-local\",\"messages\":[{\"role\":\"user\",\"content\":\"Say hello from LiteLLM.\"}]}"
```

Use your real `LITELLM_MASTER_KEY` if you changed it in `.env`.

## Use With n8n

Use an HTTP Request node:

```text
Method: POST
URL: http://litellm:4000/v1/chat/completions
Header: Authorization: Bearer <LITELLM_MASTER_KEY>
Header: Content-Type: application/json
Body: {"model":"qwen3-local","messages":[{"role":"user","content":"Your prompt"}]}
```

## Use With Open WebUI

Use LiteLLM as an OpenAI-compatible provider:

```text
Base URL: http://localhost:4000/v1
API key: value of LITELLM_MASTER_KEY
Model: qwen3-local
```

## Add Cloud Providers Later

Put keys in `~/ai-stack/.env`:

```bash
OPENAI_API_KEY=...
GEMINI_API_KEY=...
```

Then add provider entries to `litellm/config.yaml` and restart:

```bash
cd ~/ai-stack
docker compose restart litellm
```

Keep `.env` private.
'

  write_file "${AI_STACK_DIR}/qdrant/README.md" '# Qdrant

Qdrant is the vector database in this stack. It stores embeddings so RAG tools can find text chunks that are semantically close to a question.

## URL

Dashboard:

```text
http://localhost:6333/dashboard
```

API from host:

```text
http://localhost:6333
```

API from Docker services:

```text
http://qdrant:6333
```

## What Qdrant Does

Qdrant stores points. A point usually has:

- an ID
- a vector embedding
- payload metadata such as source file, page number, text chunk, tags, or timestamps

Qdrant does not read PDFs, split documents, or call models by itself. Your RAG code or tool does that part.

## Basic RAG Flow

1. Put files in `~/ai-stack/rag-labs/docs`.
2. Split each file into chunks.
3. Create embeddings with an embedding model such as `nomic-embed-text`.
4. Store each chunk and vector in Qdrant.
5. At question time, embed the question.
6. Search Qdrant for matching chunks.
7. Send the question plus retrieved chunks to a chat model.

## Quick API Checks

List collections:

```bash
curl http://localhost:6333/collections
```

The installer creates `local_docs` for `nomic-embed-text` style 768-dimension vectors. To recreate it manually:

```bash
curl -X PUT http://localhost:6333/collections/local_docs \
  -H "Content-Type: application/json" \
  -d "{\"vectors\":{\"size\":768,\"distance\":\"Cosine\"}}"
```

If you use a different embedding model, confirm its vector size and adjust `size`.

Delete the starter collection only if you want to reset it:

```bash
curl -X DELETE http://localhost:6333/collections/local_docs
```

## Persistence

Data is stored in the Docker named volume `ai-stack_qdrant_storage` unless you change the compose project name.

Safe restart:

```bash
cd ~/ai-stack
docker compose restart qdrant
```

Do not run `docker compose down -v` unless you intentionally want to delete Qdrant data.
'

  write_file "${AI_STACK_DIR}/n8n/README.md" '# n8n

n8n is the workflow automation tool in this stack. Use it to connect local models, HTTP APIs, files, approvals, notifications, and repeatable jobs.

## URL

`http://localhost:5678`

## What It Is Good For

- Manually triggered local AI experiments.
- Watch-folder style workflows.
- Calling Ollama, LiteLLM, and Qdrant.
- Building low-risk automations before giving agents broader permissions.
- Creating drafts and summaries that you review before sending anywhere.

## Network Names From Inside n8n

Use these URLs in n8n nodes:

```text
Ollama:  http://host.docker.internal:11434
LiteLLM: http://litellm:4000/v1
Qdrant:  http://qdrant:6333
```

## Sample Workflows

The installer places importable examples in:

```text
~/ai-stack/n8n/workflows/
```

Samples:

- `01_ollama_local_prompt.json` calls native Ollama directly.
- `02_qdrant_collections.json` lists Qdrant collections.
- `03_litellm_chat_completion.json` calls the LiteLLM gateway.

Import them from the n8n UI:

1. Open `http://localhost:5678`.
2. Create the first owner account.
3. Use the menu to import a workflow from file.
4. Pick one JSON file from `~/ai-stack/n8n/workflows`.
5. Run it manually first.

## Safety Pattern

Start with manual triggers. Add file watchers, webhooks, email, shell commands, or external writes only after you understand exactly what the workflow does.
'

  write_file "${AI_STACK_DIR}/rag-labs/README.md" '# RAG Labs

This folder is for retrieval augmented generation experiments.

## Subfolders

```text
docs/      Put sample PDFs, Markdown, text, and notes here.
scripts/   Put ingestion and test scripts here.
indexes/   Put generated local indexes here if you are not using Qdrant.
```

## Recommended First Exercise

1. Put a few non-sensitive documents in `docs/`.
2. Use Open WebUI Knowledge first to understand the workflow.
3. Then build a small Python script that:
   - reads files
   - chunks text
   - calls Ollama embeddings
   - stores vectors in Qdrant
   - retrieves matches for a question

Qdrant is the database. Ollama creates embeddings. The script or RAG tool glues them together.
'

  write_file "${AI_STACK_DIR}/rag-labs/scripts/qdrant_smoke_test.sh" '#!/usr/bin/env bash
set -euo pipefail

echo "Qdrant collections:"
curl -fsS http://localhost:6333/collections
echo

echo "LiteLLM models:"
curl -fsS http://localhost:4000/v1/models \
  -H "Authorization: Bearer ${LITELLM_MASTER_KEY:-sk-local-litellm-change-me}"
echo

echo "Ollama tags:"
curl -fsS http://localhost:11434/api/tags
echo
'

  write_file "${AI_STACK_DIR}/model-tests/README.md" '# Model Tests

Use this folder to compare local models with repeatable prompts.

## Suggested Workflow

1. Put prompts in `prompts/`.
2. Run the same prompt against `qwen3:14b`, `qwen2.5-coder:14b`, `deepseek-r1:14b`, and `gemma3:12b`.
3. Save outputs in `results/` with the model name and date.
4. Compare quality, speed, hallucinations, and usefulness.

Repeatable tests are more useful than one-off impressions.
'

  write_file "${AI_STACK_DIR}/model-tests/prompts/local_smoke_test.md" '# Local Model Smoke Test

Use this prompt to compare local models:

```text
You are running on my local AI workstation. Explain the role of Ollama, Open WebUI, Qdrant, n8n, and LiteLLM in five concise bullets. Then suggest one safe first project.
```
'

  write_file "${AI_STACK_DIR}/agents/README.md" '# Agents

This folder is for controlled agent experiments.

## Suggested Subfolders

- `cline-test-repos/` for repositories you let Cline or Continue inspect.
- `n8n-workflows/` for workflow drafts before importing them into n8n.

## Safety Notes

- Use local models first for private files.
- Give agents the smallest useful permissions.
- Prefer manual approvals for shell commands, browser actions, email, and file writes.
- Keep experiments separate from important repos until you trust the workflow.
'
}

fix_stack_ownership() {
  log "Fixing stack file ownership"

  if [[ "${DRY_RUN}" == "1" ]]; then
    printf '+ sudo chown -R %s:%s %s\n' "${TARGET_USER}" "${TARGET_GROUP}" "${AI_STACK_DIR}"
    printf '+ chmod +x %s\n' "${AI_STACK_DIR}/rag-labs/scripts/qdrant_smoke_test.sh"
    return
  fi

  sudo chown -R "${TARGET_USER}:${TARGET_GROUP}" "${AI_STACK_DIR}"
  chmod +x "${AI_STACK_DIR}/rag-labs/scripts/qdrant_smoke_test.sh" || true
}

compose_up() {
  [[ "${START_DOCKER_STACK}" == "1" ]] || {
    log "Skipping docker compose up"
    return
  }

  if ! have_cmd docker; then
    warn "docker command not found; skipping container startup."
    return
  fi

  log "Starting Docker services"

  if [[ "${DRY_RUN}" == "1" ]]; then
    printf '+ sudo docker compose --project-directory %s up -d\n' "${AI_STACK_DIR}"
  else
    sudo docker compose --project-directory "${AI_STACK_DIR}" up -d
  fi
}

configure_qdrant() {
  [[ "${START_DOCKER_STACK}" == "1" ]] || return

  log "Configuring starter Qdrant collection"

  if [[ "${DRY_RUN}" == "1" ]]; then
    printf '+ wait for Qdrant and create local_docs collection with 768-dimension cosine vectors\n'
    return
  fi

  have_cmd curl || {
    warn "curl not found; skipping Qdrant starter collection."
    return
  }

  for _ in $(seq 1 45); do
    if curl -fsS http://127.0.0.1:6333/collections >/dev/null 2>&1; then
      break
    fi
    sleep 2
  done

  if curl -fsS http://127.0.0.1:6333/collections/local_docs >/dev/null 2>&1; then
    log "Qdrant collection local_docs already exists"
    return
  fi

  curl -fsS -X PUT http://127.0.0.1:6333/collections/local_docs \
    -H "Content-Type: application/json" \
    -d '{"vectors":{"size":768,"distance":"Cosine"}}' >/dev/null ||
    warn "Could not create Qdrant collection local_docs. Check docker compose logs qdrant."
}

install_flatpak_apps() {
  [[ "${INSTALL_FLATPAKS}" == "1" ]] || {
    log "Skipping Flatpak apps"
    return
  }

  if ! have_cmd flatpak; then
    warn "flatpak command not found; skipping Flatpak apps."
    return
  fi

  log "Installing Flatpak apps from Flathub"

  if [[ "${DRY_RUN}" == "1" ]]; then
    printf '+ flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo\n'
    printf '+ flatpak install --user -y flathub %s\n' "${FLATPAK_APPS[*]}"
  else
    as_target_user flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
    as_target_user flatpak install --user -y flathub "${FLATPAK_APPS[@]}"
  fi
}

install_vscode_extensions() {
  [[ "${INSTALL_VSCODE_EXTENSIONS}" == "1" ]] || {
    log "Skipping VS Code extensions"
    return
  }

  log "Installing VS Code extensions"

  local code_cmd=()
  if have_cmd code; then
    code_cmd=(code)
  elif have_cmd flatpak && flatpak info --user com.visualstudio.code >/dev/null 2>&1; then
    code_cmd=(flatpak run com.visualstudio.code)
  else
    warn "VS Code command not found; install extensions from the VS Code UI later."
    return
  fi

  for extension in "${VSCODE_EXTENSIONS[@]}"; do
    if [[ "${DRY_RUN}" == "1" ]]; then
      printf '+ %s --install-extension %s\n' "${code_cmd[*]}" "${extension}"
    else
      as_target_user "${code_cmd[@]}" --install-extension "${extension}" || warn "Could not install VS Code extension ${extension}."
    fi
  done
}

install_cursor_if_available() {
  [[ "${INSTALL_CURSOR}" == "1" ]] || {
    log "Skipping Cursor"
    return
  }

  local cursor_deb="${CURSOR_DEB:-}"
  if [[ -z "${cursor_deb}" ]]; then
    cursor_deb="${TARGET_HOME}/Downloads/cursor_3.3.27_amd64.deb"
  fi

  if [[ -f "${cursor_deb}" ]]; then
    log "Installing Cursor from ${cursor_deb}"
    sudo_run apt install -y "${cursor_deb}"
  else
    warn "Cursor .deb not found at ${cursor_deb}; skipping. Set CURSOR_DEB=/path/to/cursor.deb to install it."
  fi
}

validation_summary() {
  log "Validation commands"

  if have_cmd nvidia-smi; then
    nvidia-smi || true
  else
    warn "nvidia-smi is not available yet. Reboot may be required after NVIDIA driver install."
  fi

  if have_cmd docker; then
    sudo docker compose version || true
    sudo docker ps --format 'table {{.Names}}\t{{.Status}}\t{{.Ports}}' || true
  fi

  if have_cmd ollama; then
    ollama --version || true
    ollama list || true
  fi

  cat <<EOF

Setup complete.

Local URLs:
  Ollama API:  http://localhost:11434
  Open WebUI:  http://localhost:3000
  Qdrant:      http://localhost:6333/dashboard
EOF

  if [[ "${WITH_PLANNED_STACK}" == "1" ]]; then
    cat <<EOF
  n8n:         http://localhost:5678
  LiteLLM:     http://localhost:4000
EOF
  fi

  cat <<EOF

Important:
  - Log out/in or reboot so ${TARGET_USER} gets Docker group membership.
  - Reboot after NVIDIA driver changes before judging GPU availability.
  - Ollama models are stored in ${OLLAMA_MODELS_DIR}.
EOF
}

main() {
  parse_args "$@"
  detect_target_user
  preflight

  log "Target user: ${TARGET_USER}"
  log "Project root: ${PROJECT_ROOT}"

  apt_update_and_packages
  install_docker_ce
  create_project_layout
  install_ollama
  pull_ollama_models
  write_compose_files
  write_planned_stack_files
  write_stack_readmes
  fix_stack_ownership
  compose_up
  configure_qdrant
  install_flatpak_apps
  install_vscode_extensions
  install_cursor_if_available
  validation_summary
}

main "$@"
