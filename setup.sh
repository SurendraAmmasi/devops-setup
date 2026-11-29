#!/usr/bin/env bash
# shellcheck disable=SC2088
# =============================================================================
#  devops-setup — Ubuntu DevOps workstation bootstrap (WSL or regular Ubuntu)
#
#  Usage:
#    ./setup.sh                 run every step, asking before each one
#    ./setup.sh -y              run every step without asking
#    ./setup.sh --list          show the steps and what each installs
#    ./setup.sh --only zsh,neovim
#    ./setup.sh --skip docker,cloud
#    TIMEZONE=Asia/Kolkata ./setup.sh
#
#  Safe to re-run: steps check what's already there. Existing config files
#  are backed up as <file>.bak-<timestamp> before being replaced.
# =============================================================================
set -euo pipefail

# ----------------------------- configuration ---------------------------------
# DevOps CLIs installed per-user through mise (latest versions).
# Pin with e.g. "kubectl@1.35". Add "go", "kind", "opentofu", etc. if you want them.
MISE_TOOLS="${MISE_TOOLS:-kubectl helm k9s kubectx kubens stern terraform yq lazygit tree-sitter}"

# Timezone set in the "base" step (list: timedatectl list-timezones). Empty = leave as is.
TIMEZONE="${TIMEZONE-Asia/Kolkata}"

# LazyVim extras (see :LazyExtras inside Neovim for the full list)
NVIM_EXTRAS="${NVIM_EXTRAS:-lang.docker lang.yaml lang.helm lang.terraform lang.ansible lang.json lang.toml lang.markdown lang.python ai.claudecode}"

# Order matters: "dotfiles" must run after "zsh" so config/zshrc ends up in ~/.zshrc
# once Oh My Zsh is installed.
STEPS=(base cli wsl zsh tools docker cloud neovim dotfiles font git)
# -----------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONFIG_DIR="$SCRIPT_DIR/config"
TS="$(date +%Y%m%d-%H%M%S)"
ASSUME_YES=0
ONLY=""
SKIP=""

log()  { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '\033[1;32m  ✓ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m  ! %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31m  ✗ %s\033[0m\n' "$*"; exit 1; }
has()  { command -v "$1" >/dev/null 2>&1; }
backup() { [[ -e "$1" ]] && cp -a "$1" "$1.bak-$TS" && info "backed up $1 → $1.bak-$TS"; return 0; }
apt_install() { sudo DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"; }

# ------------------------------ environment ----------------------------------
IS_WSL=0
if grep -qiE "microsoft|wsl" /proc/version 2>/dev/null || [[ -n "${WSL_DISTRO_NAME:-}" ]]; then IS_WSL=1; fi
ENV_NAME=$([[ $IS_WSL == 1 ]] && echo "WSL" || echo "Ubuntu (native)")

case "$(uname -m)" in
  x86_64)  NVIM_ARCH="x86_64"; AWS_ARCH="x86_64" ;;
  aarch64) NVIM_ARCH="arm64";  AWS_ARCH="aarch64" ;;
  *) die "Unsupported CPU architecture: $(uname -m)" ;;
esac

# ------------------------------ step catalogue -------------------------------
describe() {
  case "$1" in
    base)     echo "System update + build tools, git, curl, jq, tmux, btop, network tools, Python/pipx, Node.js; timezone ${TIMEZONE:-unchanged}" ;;
    cli)      echo "Modern CLI: ripgrep, fd, bat, eza, fzf, zoxide" ;;
    wsl)      echo "WSL only: /etc/wsl.conf (systemd on, Windows PATH off for fast completion)" ;;
    zsh)      echo "zsh + Oh My Zsh + autosuggestions, syntax-highlighting, completions, fzf-tab + Starship prompt" ;;
    tools)    echo "mise + DevOps CLIs: $MISE_TOOLS" ;;
    docker)   echo "Docker Engine + compose + buildx (skip if you use Docker Desktop)" ;;
    cloud)    echo "AWS CLI v2 + Ansible (pipx)" ;;
    neovim)   echo "Neovim (latest stable) + LazyVim + extras: $NVIM_EXTRAS" ;;
    dotfiles) echo "Install config/zshrc → ~/.zshrc, config/starship.toml → ~/.config/starship.toml, skip_global_compinit in ~/.zshenv" ;;
    font)     echo "JetBrainsMono Nerd Font (desktop Ubuntu: installed; WSL/servers: instructions for your local terminal)" ;;
    git)      echo "git user.name/email + defaults, ed25519 SSH key if none exists" ;;
  esac
}

usage() { sed -n '4,15p' "$0" | sed 's/^# \{0,1\}//'; }

list_steps() {
  echo "Environment detected: $ENV_NAME"; echo
  for s in "${STEPS[@]}"; do printf '  %-9s %s\n' "$s" "$(describe "$s")"; done
}

# --------------------------------- args --------------------------------------
while [[ $# -gt 0 ]]; do
  case "$1" in
    -y|--yes)  ASSUME_YES=1 ;;
    --only)    ONLY="${2:?--only needs a value}"; shift ;;
    --skip)    SKIP="${2:?--skip needs a value}"; shift ;;
    --list)    list_steps; exit 0 ;;
    -h|--help) usage; exit 0 ;;
    *) die "Unknown option: $1 (see --help)" ;;
  esac
  shift
done

in_list() { [[ ",$2," == *",$1,"* ]]; }

want() {
  local s="$1"
  [[ -n "$ONLY" ]] && ! in_list "$s" "$ONLY" && return 1
  [[ -n "$SKIP" ]] &&   in_list "$s" "$SKIP" && return 1
  [[ $ASSUME_YES == 1 ]] && return 0
  local reply
  printf '\n\033[1m[%s]\033[0m %s\n  Run this step? [Y/n] ' "$s" "$(describe "$s")"
  read -r reply </dev/tty || reply=""
  [[ -z "$reply" || "$reply" =~ ^[Yy] ]]
}

# --------------------------------- steps -------------------------------------
step_base() {
  log "base: system update + core packages"
  sudo apt-get update -y
  sudo DEBIAN_FRONTEND=noninteractive apt-get upgrade -y
  apt_install build-essential ca-certificates curl wget gnupg unzip zip tar xz-utils \
              git git-lfs jq tree htop btop tmux shellcheck man-db \
              dnsutils iputils-ping net-tools netcat-openbsd traceroute whois openssh-client rsync \
              python3 python3-pip python3-venv pipx nodejs npm fontconfig tzdata
  if [[ $IS_WSL == 0 ]]; then
    apt_install xclip wl-clipboard || warn "clipboard tools not installed"
  fi
  mkdir -p "$HOME/.local/bin"
  ok "core packages installed"
  if [[ -n "$TIMEZONE" ]]; then
    if [[ -f "/usr/share/zoneinfo/$TIMEZONE" ]]; then
      # works with or without systemd (WSL before its first restart)
      sudo ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
      echo "$TIMEZONE" | sudo tee /etc/timezone >/dev/null
      ok "timezone: $TIMEZONE ($(date +%H:%M))"
    else
      warn "unknown timezone '$TIMEZONE' – skipped"
    fi
  fi
}

step_cli() {
  log "cli: modern command-line tools"
  local p
  for p in ripgrep fd-find bat eza fzf zoxide; do
    apt_install "$p" >/dev/null || warn "$p not available from apt – skipped"
  done
  mkdir -p "$HOME/.local/bin"
  has fdfind && ln -sf "$(command -v fdfind)" "$HOME/.local/bin/fd"
  has batcat && ln -sf "$(command -v batcat)" "$HOME/.local/bin/bat"
  ok "ripgrep, fd, bat, eza, fzf, zoxide"
}

step_wsl() {
  if [[ $IS_WSL == 0 ]]; then info "not running on WSL – nothing to do"; return; fi
  log "wsl: /etc/wsl.conf"
  if grep -q "appendWindowsPath *= *false" /etc/wsl.conf 2>/dev/null; then ok "already configured"; return; fi
  [[ -f /etc/wsl.conf ]] && sudo cp -a /etc/wsl.conf "/etc/wsl.conf.bak-$TS"
  sudo tee /etc/wsl.conf >/dev/null <<EOF
[boot]
systemd=true

[interop]
enabled=true
appendWindowsPath=false

[user]
default=$USER
EOF
  ok "written – run 'wsl --shutdown' in PowerShell afterwards"
}

step_zsh() {
  log "zsh: shell, Oh My Zsh, plugins, Starship"
  has zsh || apt_install zsh
  if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
    # the empty "" is $0 for sh -c; --keep-zshrc stops the installer replacing ~/.zshrc
    RUNZSH=no CHSH=no KEEP_ZSHRC=yes \
      sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)" "" --keep-zshrc
  fi
  local zc="$HOME/.oh-my-zsh/custom/plugins" repo
  for repo in zsh-users/zsh-autosuggestions zsh-users/zsh-syntax-highlighting \
              zsh-users/zsh-completions Aloxaf/fzf-tab; do
    [[ -d "$zc/${repo#*/}" ]] || git clone --depth=1 "https://github.com/$repo" "$zc/${repo#*/}"
  done
  if ! has starship && [[ ! -x "$HOME/.local/bin/starship" ]]; then
    curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin"
  fi
  local zsh_path; zsh_path="$(command -v zsh)"
  if [[ "$(getent passwd "$USER" | cut -d: -f7)" != "$zsh_path" ]]; then
    sudo chsh -s "$zsh_path" "$USER"
  fi
  ok "zsh is the default shell (open a new terminal)"
}

step_tools() {
  log "tools: mise + DevOps CLIs"
  if ! has mise && [[ ! -x "$HOME/.local/bin/mise" ]]; then
    curl -fsSL https://mise.run | sh
  fi
  export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"
  local t
  for t in $MISE_TOOLS; do
    if mise use -g -y "$t" >/dev/null 2>&1; then ok "$t"; else warn "$t failed – retry later with: mise use -g $t"; fi
  done
}

step_docker() {
  log "docker: Docker Engine"
  if ! has docker; then
    sudo install -m 0755 -d /etc/apt/keyrings
    sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
    sudo chmod a+r /etc/apt/keyrings/docker.asc
    local codename
    codename="$(. /etc/os-release && echo "${UBUNTU_CODENAME:-$VERSION_CODENAME}")"
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $codename stable" \
      | sudo tee /etc/apt/sources.list.d/docker.list >/dev/null
    if sudo apt-get update -y && apt_install docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin; then
      ok "Docker CE installed from docker.com"
    else
      warn "docker.com has no packages for '$codename' yet – using Ubuntu's docker.io"
      sudo rm -f /etc/apt/sources.list.d/docker.list
      sudo apt-get update -y
      apt_install docker.io docker-compose-v2 docker-buildx
    fi
  else
    ok "docker already installed"
  fi
  sudo usermod -aG docker "$USER"
  sudo systemctl enable --now docker 2>/dev/null || info "docker service will start after a restart"
  ok "added $USER to docker group (log out/in or restart WSL)"
}

step_cloud() {
  log "cloud: AWS CLI v2 + Ansible"
  if ! has aws; then
    local tmp; tmp="$(mktemp -d)"
    curl -fsSL "https://awscli.amazonaws.com/awscli-exe-linux-${AWS_ARCH}.zip" -o "$tmp/awscliv2.zip"
    unzip -q "$tmp/awscliv2.zip" -d "$tmp"
    sudo "$tmp/aws/install" --update
    rm -rf "$tmp"
  fi
  ok "aws $(aws --version 2>&1 | cut -d' ' -f1)"
  has pipx || apt_install pipx
  pipx install ansible-core >/dev/null 2>&1 || pipx upgrade ansible-core >/dev/null 2>&1 || true
  pipx ensurepath >/dev/null 2>&1 || true
  ok "ansible"
}

step_neovim() {
  log "neovim: latest stable + LazyVim"
  local tmp; tmp="$(mktemp -d)"
  curl -fsSL "https://github.com/neovim/neovim/releases/download/stable/nvim-linux-${NVIM_ARCH}.tar.gz" -o "$tmp/nvim.tar.gz"
  sudo rm -rf /opt/nvim && sudo mkdir -p /opt/nvim
  sudo tar -xzf "$tmp/nvim.tar.gz" -C /opt/nvim --strip-components=1
  sudo ln -sf /opt/nvim/bin/nvim /usr/local/bin/nvim
  rm -rf "$tmp"
  ok "$(nvim --version | head -1)"

  local cfg="$HOME/.config/nvim"
  if [[ -d "$cfg" && ! -f "$cfg/lua/config/lazy.lua" ]]; then
    warn "$cfg exists but isn't LazyVim – moving it to $cfg.bak-$TS"
    mv "$cfg" "$cfg.bak-$TS"
  fi
  if [[ ! -d "$cfg" ]]; then
    git clone --depth=1 https://github.com/LazyVim/starter "$cfg"
    rm -rf "$cfg/.git"
  fi

  # Enable extras in lazy.lua, right after the LazyVim core import
  # (LazyVim requires: core → extras → your plugins). The starter is cloned above.
  local lazy="$cfg/lua/config/lazy.lua"
  local core='import = "lazyvim.plugins"'
  if [[ ! -f "$lazy" ]]; then
    warn "$lazy not found – extras not enabled; use :LazyExtras inside nvim"
  elif grep -q "devops-setup extras" "$lazy"; then
    ok "extras block already in lazy.lua"
  else
    local block="    -- devops-setup extras (edit here or use :LazyExtras)"
    local e
    for e in $NVIM_EXTRAS; do block+=$'\n'"    { import = \"lazyvim.plugins.extras.$e\" },"; done
    if grep -qF "$core" "$lazy"; then
      backup "$lazy"
      BLK="$block" CORE="$core" awk '{ print } !done && index($0, ENVIRON["CORE"]) { print ENVIRON["BLK"]; done=1 }' \
        "$lazy" > "$lazy.tmp" && mv "$lazy.tmp" "$lazy"
      ok "extras enabled: $NVIM_EXTRAS"
    else
      warn "couldn't find the LazyVim import in lazy.lua – enable extras with :LazyExtras"
    fi
  fi

  mkdir -p "$cfg/lua/plugins" "$cfg/lua/config"
  install -m 0644 "$CONFIG_DIR/nvim/devops.lua" "$cfg/lua/plugins/devops.lua"
  backup "$cfg/lua/config/options.lua"
  install -m 0644 "$CONFIG_DIR/nvim/options.lua" "$cfg/lua/config/options.lua"

  # tree-sitter CLI up front avoids the "Package is already installing" race on first launch
  has tree-sitter || { has mise && mise use -g -y tree-sitter >/dev/null 2>&1; } || true

  info "installing plugins (first run can take a minute)…"
  nvim --headless "+Lazy! sync" +qa >/dev/null 2>&1 || warn "plugin install will finish on first 'nvim' launch"
  ok "LazyVim ready – open nvim and wait for Mason to finish"
}

step_dotfiles() {
  log "dotfiles: zshrc + starship.toml"
  backup "$HOME/.zshrc"
  install -m 0644 "$CONFIG_DIR/zshrc" "$HOME/.zshrc"
  ok "~/.zshrc"
  # Ubuntu's /etc/zsh/zshrc runs its own compinit; Oh My Zsh already does it.
  # Skipping the global one avoids a second completion cache and slower startup.
  grep -qs "skip_global_compinit" "$HOME/.zshenv" || echo "skip_global_compinit=1" >> "$HOME/.zshenv"
  ok "$HOME/.zshenv (skip_global_compinit)"
  mkdir -p "$HOME/.config"
  backup "$HOME/.config/starship.toml"
  install -m 0644 "$CONFIG_DIR/starship.toml" "$HOME/.config/starship.toml"
  ok "~/.config/starship.toml"
}

step_font() {
  log "font: JetBrainsMono Nerd Font"
  if [[ $IS_WSL == 1 ]]; then
    info "On WSL the font must be installed in WINDOWS:"
    info "  1. Download JetBrainsMono from https://www.nerdfonts.com/font-downloads"
    info "  2. Extract, select all .ttf files → right-click → Install"
    info "  3. Windows Terminal → Settings → Ubuntu → Appearance → Font face → JetBrainsMono Nerd Font"
    return
  fi
  if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && ! has gnome-shell && ! has plasmashell; then
    info "No desktop detected (server/SSH): fonts are drawn by the terminal on the machine you"
    info "connect FROM – install JetBrainsMono Nerd Font there (nerdfonts.com) and select it."
    return
  fi
  local dir="$HOME/.local/share/fonts/JetBrainsMonoNerd"
  if [[ -d "$dir" ]]; then ok "already installed"; return; fi
  local tmp; tmp="$(mktemp -d)"
  curl -fsSL https://github.com/ryanoasis/nerd-fonts/releases/latest/download/JetBrainsMono.tar.xz -o "$tmp/font.tar.xz"
  mkdir -p "$dir" && tar -xJf "$tmp/font.tar.xz" -C "$dir"
  rm -rf "$tmp"
  fc-cache -f >/dev/null 2>&1 || true
  ok "installed – select 'JetBrainsMono Nerd Font' in your terminal's preferences"
}

step_git() {
  log "git: identity + SSH key"
  local name email
  name="$(git config --global user.name || true)"
  email="$(git config --global user.email || true)"
  if [[ -z "$name" || -z "$email" ]]; then
    if [[ $ASSUME_YES == 1 ]]; then
      warn "git name/email not set – run: git config --global user.name/user.email"
    else
      [[ -z "$name"  ]] && { printf '  Git name: ';  read -r name  </dev/tty; }
      [[ -z "$email" ]] && { printf '  Git email: '; read -r email </dev/tty; }
      [[ -n "$name"  ]] && git config --global user.name "$name"
      [[ -n "$email" ]] && git config --global user.email "$email"
    fi
  fi
  git config --global init.defaultBranch main
  git config --global core.editor nvim
  git config --global pull.rebase false
  ok "git configured${name:+ for $name}"

  if [[ ! -f "$HOME/.ssh/id_ed25519" ]]; then
    mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
    if [[ $ASSUME_YES == 1 ]]; then
      ssh-keygen -t ed25519 -C "${email:-$USER@$(hostname)}" -f "$HOME/.ssh/id_ed25519" -N "" -q
    else
      ssh-keygen -t ed25519 -C "${email:-$USER@$(hostname)}" -f "$HOME/.ssh/id_ed25519"
    fi
    ok "SSH key created"
  else
    ok "SSH key already exists"
  fi
  info "Public key (add to GitHub/GitLab → SSH keys):"
  info "$(cat "$HOME/.ssh/id_ed25519.pub")"
}

# --------------------------------- main --------------------------------------
[[ $EUID -eq 0 ]] && die "Run as your normal user (sudo is used when needed), not as root."
[[ -d "$CONFIG_DIR" ]] || die "config/ folder not found next to setup.sh"
. /etc/os-release
[[ "${ID:-}" == "ubuntu" ]] || warn "This is $PRETTY_NAME – the script targets Ubuntu and may need tweaks."

echo "devops-setup on $PRETTY_NAME ($ENV_NAME, $(uname -m))"
sudo -n true 2>/dev/null || sudo -v   # passwordless sudo (EC2, cloud images) skips the prompt

DONE=()
for s in "${STEPS[@]}"; do
  if want "$s"; then "step_$s"; DONE+=("$s"); fi
done

log "Finished: ${DONE[*]:-nothing}"
cat <<EOF

Next:
$( [[ $IS_WSL == 1 ]] && echo "  • In Windows PowerShell run:  wsl --shutdown   then reopen Ubuntu" || echo "  • Log out and back in (new shell + docker group)" )
  • Run 'nvim', let plugins and Mason finish, then ':checkhealth'
  • Verify everything: see README.md → "Verify"
EOF
