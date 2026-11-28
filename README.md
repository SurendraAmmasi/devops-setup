# devops-setup

Turns a fresh **Ubuntu** install, either under **WSL** on Windows or on its own (desktop, VM or server), into a DevOps workstation:

- **zsh** with autocomplete: suggestions from your history, a Tab menu with search, completions for kubectl, helm, terraform and aws, and the Starship prompt
- **Neovim + LazyVim** set up like an IDE for YAML, Kubernetes, Helm, Terraform, Docker, Ansible, Bash and Python
- **DevOps CLIs:** kubectl, helm, k9s, kubectx/kubens, stern, terraform, yq, lazygit, Docker, AWS CLI, Ansible

The script detects whether it's running on WSL and adjusts. Every step is optional, asks before it runs, and is safe to run again.

```
devops-setup/
├── setup.sh                 # the installer (run ./setup.sh --help)
├── verify.sh                # checks the result: PASS / WARN / FAIL
├── README.md
└── config/                  # plain config files – edit these to customise
    ├── zshrc                → ~/.zshrc
    ├── starship.toml        → ~/.config/starship.toml
    └── nvim/
        ├── options.lua      → ~/.config/nvim/lua/config/options.lua
        └── devops.lua       → ~/.config/nvim/lua/plugins/devops.lua
```

---

## Quick start

### On Windows (WSL)

1. In **PowerShell (Admin)**, install Ubuntu, then open it and create your user:
   ```powershell
   wsl --install -d Ubuntu-26.04      # see choices with: wsl --list --online
   ```
2. Inside Ubuntu:
   ```bash
   git clone <your-repo-url> ~/devops-setup    # or copy the folder in from Windows:
   # cp -r /mnt/c/Users/<you>/Downloads/devops-setup ~/
   cd ~/devops-setup && ./setup.sh
   ```
3. When it finishes, run `wsl --shutdown` in **PowerShell** and reopen Ubuntu.
4. Install the Nerd Font on **Windows** (see [Font](#font)).

> Keep your projects in the Linux file system (`~/code`), not under `/mnt/c`. File access and git are many times faster there.

### On regular Ubuntu

```bash
git clone <your-repo-url> ~/devops-setup
cd ~/devops-setup && ./setup.sh
```
Log out and back in afterwards, so zsh and the docker group take effect. Then select **JetBrainsMono Nerd Font** in your terminal's preferences.

---

## Options

```bash
./setup.sh                      # every step, asks [Y/n] before each one
./setup.sh -y                   # every step, no questions
./setup.sh --list               # show the steps and what each installs
./setup.sh --only zsh,dotfiles  # run only these steps
./setup.sh --skip docker,cloud  # run everything except these
```

You can override the tool lists with environment variables:
```bash
MISE_TOOLS="kubectl helm k9s kind go" ./setup.sh --only tools
NVIM_EXTRAS="lang.yaml lang.terraform lang.go" ./setup.sh --only neovim
TIMEZONE="Europe/London" ./setup.sh --only base     # default Asia/Kolkata; TIMEZONE="" leaves it alone
```

---

## What gets installed

| Step | Installs / changes | WSL | Native |
|---|---|:-:|:-:|
| `base` | `apt upgrade`; build-essential, git, git-lfs, curl, wget, unzip, jq, tree, htop, btop, tmux, shellcheck; network tools (dig, ping, netstat, nc, traceroute, whois, rsync); Python 3, pipx, Node.js/npm. On native Ubuntu also xclip and wl-clipboard for the clipboard. Sets the timezone (default `Asia/Kolkata`; WSL starts on UTC) | ✓ | ✓ |
| `cli` | ripgrep (`rg`), fd, bat, eza, fzf, zoxide (adds `fd`/`bat` symlinks in `~/.local/bin`) | ✓ | ✓ |
| `wsl` | `/etc/wsl.conf`: `systemd=true`, `appendWindowsPath=false` (fast tab-completion) | ✓ | skipped |
| `zsh` | zsh (made the default shell), Oh My Zsh, zsh-autosuggestions, zsh-syntax-highlighting, zsh-completions, fzf-tab, Starship | ✓ | ✓ |
| `tools` | [mise](https://mise.jdx.dev) plus kubectl, helm, k9s, kubectx/kubens, stern, terraform, yq, lazygit, tree-sitter (all per-user, latest versions) | ✓ | ✓ |
| `docker` | Docker Engine, compose and buildx from docker.com (falls back to Ubuntu's `docker.io` if docker.com has no packages for this release); adds you to the `docker` group | ✓ | ✓ |
| `cloud` | AWS CLI v2 (`/usr/local/bin/aws`), Ansible via pipx | ✓ | ✓ |
| `neovim` | Latest stable Neovim in `/opt/nvim`, LazyVim starter, language packs (docker, yaml, helm, terraform, ansible, json, toml, markdown, python), Bash LSP, clipboard setup | ✓ | ✓ |
| `dotfiles` | Copies `config/zshrc` and `config/starship.toml` into place; adds `skip_global_compinit=1` to `~/.zshenv` | ✓ | ✓ |
| `font` | JetBrainsMono Nerd Font: installed on desktop Ubuntu; on WSL or a server reached over SSH (e.g. EC2), prints the steps for installing it on the computer you connect from | instructions | ✓ (desktop) |
| `git` | Asks for your git name and email; sets `init.defaultBranch main`, `core.editor nvim` and `pull.rebase false`; creates an ed25519 SSH key if you don't have one | ✓ | ✓ |

**Disk:** about 2.5–3 GB on top of the base system. **Background services:** only the Docker daemon. To stop it starting automatically, run `sudo systemctl disable docker`, then use `sudo systemctl start docker` when you need it.

Existing files are **backed up** as `<file>.bak-<timestamp>` before being replaced. Put machine-specific shell settings in `~/.zshrc.local`, which the setup never overwrites.

---

## After installing

### Font
Icons in the prompt, `ls` output and Neovim need a Nerd Font **in the terminal app**:
- **WSL:** download *JetBrainsMono* from <https://www.nerdfonts.com/font-downloads> on Windows, extract it, select all `.ttf` files → right-click → Install. Then go to Windows Terminal → Settings (`Ctrl+,`) → **Ubuntu** profile → Appearance → Font face → **JetBrainsMono Nerd Font** → Save.
- **Native:** the `font` step installs it. Choose it in your terminal's preferences.

Test with `echo -e "   "`. You should see four icons, not boxes.

### SSH key
Copy the public key and add it to GitHub (Settings → SSH and GPG keys) or GitLab (Preferences → SSH Keys):
```bash
cat ~/.ssh/id_ed25519.pub | clip        # WSL (copies to the Windows clipboard)
cat ~/.ssh/id_ed25519.pub | xclip -sel c # native X11  (wl-copy on Wayland)
ssh -T git@github.com                    # test the connection
```

### Neovim first launch
Run `nvim` and wait. Plugins install first, then Mason downloads the language servers. Restart it once and run `:checkhealth`. See [Troubleshooting](#troubleshooting) for which warnings to ignore.

### Cloud and cluster access
```bash
mkdir -p ~/.kube && cp /path/to/kubeconfig ~/.kube/config   # then: kctx / kns to switch
aws configure          # or: aws configure sso
```

---

## Verify

Run `bash verify.sh` (after restarting WSL or logging in again). It checks every step and prints PASS/WARN/FAIL with a total. Or check by hand:

```bash
echo $SHELL                       # /usr/bin/zsh
ps -p 1 -o comm=                  # systemd
groups | grep -o docker           # docker
docker run --rm hello-world       # "Hello from Docker!"

for t in git nvim docker kubectl helm k9s kubectx stern terraform yq lazygit aws ansible mise starship; do
  printf "%-10s " "$t"; command -v "$t" >/dev/null && echo "✓" || echo "NOT INSTALLED"
done
```
Then type `kubectl get ` (with a space at the end) and press **Tab**. A searchable menu of resources should appear.

---

## Cheat sheet

### Shell
| Key / command | Does |
|---|---|
| **→** or **Ctrl+Space** | Accept the grey autosuggestion |
| **Tab** | Fuzzy completion menu (type to filter) |
| **Ctrl+R** | Search command history |
| **Ctrl+T** | Find a file and insert its path |
| `z <part>` | Jump to a folder you've visited before |
| `Esc Esc` | Put `sudo` in front of the current or last command |
| `k`, `kctx`, `kns`, `tf`, `dc`, `lg` | kubectl, kubectx, kubens, terraform, docker compose, lazygit |
| `ll`, `lt` | Detailed list / tree view (eza) |

### Neovim (LazyVim): press **Space** and wait to see every option
| Key | Does | VS Code |
|---|---|---|
| `Space Space` | Find file | Ctrl+P |
| `Space /` | Search in project | Ctrl+Shift+F |
| `Space e` | File explorer | Sidebar |
| `Shift+h` / `Shift+l`, `Space bd` | Previous/next buffer, close buffer | Tabs |
| `Space -` / `Space \|` | Split horizontally / vertically | Split editor |
| `gd` / `gr` / `K` | Definition / references / hover docs | F12 / Shift+F12 / hover |
| `Space ca` / `Space cr` / `Space cf` | Code action / rename / format | |
| `]d` / `[d`, `Space xx` | Next/previous diagnostic, list of problems | Problems panel |
| `Space gg` | lazygit | Source control |
| `Ctrl+/` | Floating terminal | Terminal |
| `Space uC` | Pick a colour scheme (live preview) | |
| `Space sk` | Search all keymaps | Keyboard shortcuts |
| `:LazyExtras` | Turn language packs and add-ons on or off (`x`) | Extensions |

---

## Maintenance

```bash
sudo apt update && sudo apt upgrade -y   # system packages, Docker
mise upgrade                             # kubectl, helm, terraform, …
mise use -g kubectl@1.35                 # pin a version to match your cluster
pipx upgrade-all                         # ansible
nvim → :Lazy sync   and   :MasonUpdate   # plugins and language servers
docker system prune -a                   # reclaim space from old images
```
**WSL disk space:** WSL's virtual disk grows but doesn't shrink on its own. In PowerShell, run `wsl --manage <distro> --set-sparse true` once (get the name from `wsl -l -v`).

---

## Customising

- **Shell:** edit `config/zshrc`, or put personal settings in `~/.zshrc.local`. Re-apply with `./setup.sh --only dotfiles`.
- **Prompt:** edit `config/starship.toml`. To try presets, run `starship preset --list`, then `starship preset <name> -o /tmp/p.toml && export STARSHIP_CONFIG=/tmp/p.toml` to preview one in the current tab.
- **Terminal colours (WSL):** Windows Terminal → Settings → Ubuntu → Appearance → Colour scheme. You can add more from <https://windowsterminalthemes.dev> (use *Get theme*, then paste into `"schemes"` in the settings JSON).
- **Neovim language packs:** use `:LazyExtras` in Neovim, or the `NVIM_EXTRAS` variable. Extras are added to `lua/config/lazy.lua` right after the LazyVim import. Don't `import` extras from files in `lua/plugins/`.
- **Neovim colour scheme:** create `~/.config/nvim/lua/plugins/colorscheme.lua` containing
  `return { { "LazyVim/LazyVim", opts = { colorscheme = "catppuccin" } } }`

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| Tab-completion is slow (WSL) | Make sure `/etc/wsl.conf` has `appendWindowsPath=false`, then run `wsl --shutdown` |
| Icons show as boxes or `?` | The Nerd Font isn't selected in the terminal app (on WSL it must be installed on Windows) |
| `docker: permission denied` | You aren't in the docker group yet. Restart WSL, or log out and back in |
| Neovim: *"Failed to run config for nvim-treesitter … Package is already installing"* | A harmless first-launch race. Wait for `:Mason` to finish, then restart `nvim`. The `tools` step installs `tree-sitter` to prevent it |
| Neovim: *"The order of your lazy.nvim imports is incorrect"* | Extras are being imported from `lua/plugins/*.lua`. Remove them and enable via `:LazyExtras` |
| `:checkhealth` shows lots of warnings | Look only for **ERROR** under `lazyvim`, `mason`, `nvim-treesitter` and `vim.lsp`. Provider (perl/ruby/node/python) warnings and missing languages like `cargo`, `php` or `java` can be ignored |
| `code` / `explorer.exe` not found (WSL) | The Windows PATH is turned off for speed. Use the `code`, `open` and `explorer` aliases in `~/.zshrc` |
| A mise tool failed | `mise use -g <tool>` to retry; `mise ls` shows what's installed |
| `mv: cannot stat …/.zcompdump-….zwc` when a terminal opens | Harmless, and only happens while zsh rebuilds its completion cache. It stops after 2–3 starts. Make sure `~/.zshenv` contains `skip_global_compinit=1` |
| Times are 5½ hours off / UTC | `sudo timedatectl set-timezone Asia/Kolkata` (or rerun `./setup.sh --only base`) |
| Docker step: no packages for this Ubuntu release | The script falls back to Ubuntu's `docker.io` automatically |

Undo the shell change: `chsh -s /bin/bash`. Restore a config: `cp ~/.zshrc.bak-<timestamp> ~/.zshrc`.
