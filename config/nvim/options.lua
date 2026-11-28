-- ~/.config/nvim/lua/config/options.lua — managed by devops-setup
-- LazyVim's defaults: https://www.lazyvim.org/configuration/general

vim.opt.relativenumber = true

-- Language providers that LazyVim doesn't need (silences :checkhealth warnings)
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_python3_provider = 0

-- Clipboard:
--   WSL    → use the Windows clipboard via clip.exe / PowerShell
--   Ubuntu → Neovim auto-detects xclip (X11) or wl-clipboard (Wayland)
if vim.fn.has("wsl") == 1 then
  local paste = '/mnt/c/Windows/System32/WindowsPowerShell/v1.0/powershell.exe -NoLogo -NoProfile -c '
    .. '[Console]::Out.Write($(Get-Clipboard -Raw).tostring().replace("`r", ""))'
  vim.g.clipboard = {
    name = "WslClipboard",
    copy = { ["+"] = "/mnt/c/Windows/System32/clip.exe", ["*"] = "/mnt/c/Windows/System32/clip.exe" },
    paste = { ["+"] = paste, ["*"] = paste },
    cache_enabled = 0,
  }
end
