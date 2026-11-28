-- ~/.config/nvim/lua/plugins/devops.lua — managed by devops-setup
-- Language packs (docker, yaml, helm, terraform…) are LazyVim "extras" and are
-- enabled in lua/config/lazy.lua (or via :LazyExtras), NOT here — LazyVim
-- requires extras to load before your own plugin files.
return {
  -- Bash: LSP + linter + formatter
  {
    "mason-org/mason.nvim",
    opts = { ensure_installed = { "bash-language-server", "shellcheck", "shfmt" } },
  },
  {
    "neovim/nvim-lspconfig",
    opts = { servers = { bashls = {} } },
  },
}
