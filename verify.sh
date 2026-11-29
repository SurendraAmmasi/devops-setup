#!/usr/bin/env bash
# shellcheck disable=SC2088
# verify.sh — check what devops-setup installed. Run after restarting WSL / re-logging in:
#   bash verify.sh
pass=0; fail=0; warnc=0
P() { printf '  \033[32mPASS\033[0m  %s\n' "$*"; pass=$((pass+1)); }
F() { printf '  \033[31mFAIL\033[0m  %s\n' "$*"; fail=$((fail+1)); }
W() { printf '  \033[33mWARN\033[0m  %s\n' "$*"; warnc=$((warnc+1)); }
H() { printf '\n\033[1;34m%s\033[0m\n' "$*"; }
has() { command -v "$1" >/dev/null 2>&1; }
check() { if eval "$2" >/dev/null 2>&1; then P "$1"; else F "$1"; fi; }

# make per-user tools visible even when run from bash
export PATH="$HOME/.local/bin:$HOME/.local/share/mise/shims:$PATH"

IS_WSL=0; grep -qiE "microsoft|wsl" /proc/version 2>/dev/null && IS_WSL=1
. /etc/os-release
echo "Checking $PRETTY_NAME ($([[ $IS_WSL == 1 ]] && echo "WSL: ${WSL_DISTRO_NAME:-?}" || echo native))"

H "System"
check "systemd is running (PID 1)"            '[[ "$(ps -p 1 -o comm=)" == systemd ]]'
if [[ $IS_WSL == 1 ]]; then
  check "/etc/wsl.conf: systemd=true"          'grep -q "systemd *= *true" /etc/wsl.conf'
  check "/etc/wsl.conf: appendWindowsPath=false" 'grep -q "appendWindowsPath *= *false" /etc/wsl.conf'
  check "Windows PATH not in \$PATH"            '! echo "$PATH" | grep -q "/mnt/c/"'
fi
tz="$(cat /etc/timezone 2>/dev/null || readlink /etc/localtime | sed "s#.*/zoneinfo/##")"
[[ -n "$tz" && "$tz" != "Etc/UTC" && "$tz" != "UTC" ]] && P "timezone: $tz ($(date +%H:%M))" || W "timezone is UTC ($(date +%H:%M)) – fine for servers"

H "Commands on PATH"
for t in git curl jq tmux btop shellcheck rg fd bat eza fzf zoxide zsh starship mise \
         kubectl helm k9s kubectx kubens stern terraform yq lazygit tree-sitter \
         docker aws ansible nvim node python3 pipx; do
  if has "$t"; then P "$t"; else F "$t not found"; fi
done

H "Versions"
has nvim      && echo "  nvim       $(nvim --version | head -1)"
has kubectl   && echo "  kubectl    $(kubectl version --client 2>/dev/null | head -1)"
has helm      && echo "  helm       $(helm version --short 2>/dev/null)"
has terraform && echo "  terraform  $(terraform -version 2>/dev/null | head -1)"
has docker    && echo "  docker     $(docker --version 2>/dev/null)"
has aws       && echo "  aws        $(aws --version 2>&1 | cut -d' ' -f1)"

H "Docker"
check "user is in the docker group"            'id -nG "$USER" | grep -qw docker'
check "docker daemon reachable without sudo"   'docker info'
check "docker compose plugin"                  'docker compose version'
check "can run a container (hello-world)"      'docker run --rm hello-world'

H "Shell (zsh)"
check "zsh is the login shell"                 '[[ "$(getent passwd "$USER" | cut -d: -f7)" == */zsh ]]'
check "Oh My Zsh installed"                    '[[ -d ~/.oh-my-zsh ]]'
for p in zsh-autosuggestions zsh-syntax-highlighting zsh-completions fzf-tab; do
  check "plugin $p"                            "[[ -d ~/.oh-my-zsh/custom/plugins/$p ]]"
done
check "~/.zshrc from devops-setup"             'grep -q "devops-setup" ~/.zshrc'
check "~/.zshenv skip_global_compinit"         'grep -q skip_global_compinit ~/.zshenv'
check "~/.config/starship.toml"                '[[ -f ~/.config/starship.toml ]]'
errs="$(zsh -i -c exit 2>&1 >/dev/null)"
[[ -z "$errs" ]] && P "zsh starts with no errors" || F "zsh startup printed: $(echo "$errs" | head -2)"
TIMEFORMAT=%R; secs=$( { time zsh -i -c exit >/dev/null 2>&1; } 2>&1 )
echo "  zsh startup time: ${secs}s (under ~0.5s is good)"
check "alias k=kubectl"                        'zsh -i -c "alias k" 2>/dev/null | grep -q kubectl'
check "kubectl completion loaded"              'zsh -i -c "(( \${+_comps[kubectl]} ))" 2>/dev/null'

H "Neovim"
if has nvim; then
  v="$(nvim --version | head -1 | grep -oE '[0-9]+\.[0-9]+\.[0-9]+')"
  [[ "$(printf '%s\n0.11.2\n' "$v" | sort -V | head -1)" == 0.11.2 ]] && P "nvim $v (LazyVim needs ≥ 0.11.2)" || F "nvim $v is too old"
fi
check "LazyVim config present"                 '[[ -f ~/.config/nvim/lua/config/lazy.lua ]]'
lazy_lua=~/.config/nvim/lua/config/lazy.lua
extras_dir=~/.local/share/nvim/lazy/LazyVim/lua/lazyvim/plugins/extras
if [[ -f "$lazy_lua" ]]; then
  # active (non-comment) lazyvim.plugins.extras.* imports, e.g. lang.docker → lang/docker.lua
  mapfile -t extras < <(grep -vE '^[[:space:]]*--' "$lazy_lua" \
    | grep -oE 'lazyvim\.plugins\.extras\.[A-Za-z0-9_.-]+' | sed 's/^lazyvim\.plugins\.extras\.//' | sort -u)
  if (( ${#extras[@]} == 0 )); then
    W "no lazyvim.plugins.extras.* imports in lazy.lua"
  elif [[ ! -d "$extras_dir" ]]; then
    F "LazyVim not installed – can't check ${#extras[@]} extras in lazy.lua"
  else
    missing=()
    for e in "${extras[@]}"; do
      f="$extras_dir/${e//.//}"
      [[ -f "$f.lua" || -f "$f/init.lua" ]] || missing+=("$e")
    done
    if (( ${#missing[@]} == 0 )); then P "all ${#extras[@]} extras in lazy.lua exist in LazyVim"
    else F "extras in lazy.lua with no LazyVim file: ${missing[*]}"; fi
  fi
fi
check "no extras imported from lua/plugins"    '! grep -rq --exclude=example.lua "lazyvim.plugins.extras" ~/.config/nvim/lua/plugins'
check "plugins installed (lazy.nvim)"          '[[ -d ~/.local/share/nvim/lazy/LazyVim ]]'
nerr="$(timeout 60 nvim --headless "+qa" 2>&1)"
[[ -z "$nerr" ]] && P "nvim starts with no errors" || F "nvim startup printed: $(echo "$nerr" | head -2)"
n=$(ls ~/.local/share/nvim/mason/packages 2>/dev/null | wc -l)
(( n > 0 )) && P "Mason language servers installed: $n" || W "no Mason packages yet – open nvim once and wait for Mason"

H "Git"
check "git user.name set"                      'git config --global user.name'
check "git user.email set"                     'git config --global user.email'
check "SSH key ~/.ssh/id_ed25519"              '[[ -f ~/.ssh/id_ed25519.pub ]]'

H "Check by hand"
echo "  • Icons: echo -e \"\\uf31b \\ue7b5 \\uf418\"   → icons, not boxes"
echo "  • Type 'kubectl get ' then Tab → searchable menu;  type 'git' → grey suggestion"
echo "  • nvim test.yaml → completion menu appears while typing"
[[ $IS_WSL == 1 ]] && echo "  • explorer .  → opens Windows Explorer here"

printf '\n\033[1mResult: %d passed, %d warnings, %d failed\033[0m\n' "$pass" "$warnc" "$fail"
(( fail == 0 ))
