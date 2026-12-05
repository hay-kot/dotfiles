-- Language servers come from mise (.config/mise/mise.dev.toml), not Mason, so
-- neovim and the shell run the same pinned versions. nvim-lspconfig only
-- supplies the lsp/<name>.lua default configs; blink.cmp adds its completion
-- capabilities to every server through vim.lsp.config("*").

local function mise_install(tool, subpath)
  local data_dir = vim.env.MISE_DATA_DIR or vim.fs.joinpath(vim.env.HOME, ".local/share/mise")
  local matches = vim.fn.glob(vim.fs.joinpath(data_dir, "installs", tool, "*", subpath), false, true)
  return matches[#matches]
end

-- lspconfig's gopls root_dir runs `go env GOROOT` and `go env GOMODCACHE` on
-- every Go buffer, and each spawn blocks the UI for ~20ms here. mise exports
-- GOROOT, and GOMODCACHE falls back to the documented default.
local function go_dirs()
  local goroot = vim.env.GOROOT
  local modcache = vim.env.GOMODCACHE
  if not modcache or modcache == "" then
    local gopath = vim.env.GOPATH
    if not gopath or gopath == "" then
      gopath = vim.fs.joinpath(vim.env.HOME, "go")
    end
    modcache = vim.fs.joinpath(vim.split(gopath, ":")[1], "pkg", "mod")
  end
  return { goroot and vim.fs.joinpath(goroot, "src") or nil, modcache }
end

local function gopls_root_dir(bufnr, on_dir)
  local fname = vim.api.nvim_buf_get_name(bufnr)
  -- Files in the stdlib or module cache join the running client instead of
  -- starting a gopls rooted there.
  for _, dir in pairs(go_dirs()) do
    if vim.startswith(fname, dir) then
      local clients = vim.lsp.get_clients({ name = "gopls" })
      if #clients > 0 then
        return on_dir(clients[#clients].config.root_dir)
      end
    end
  end
  on_dir(vim.fs.root(fname, "go.work") or vim.fs.root(fname, "go.mod") or vim.fs.root(fname, ".git"))
end

local function iferr()
  local bpos = vim.fn.wordcount().cursor_bytes
  local content = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local out = vim.fn.systemlist("iferr -pos " .. bpos, content)
  if #out == 1 then
    vim.notify("iferr: no error value at the cursor", vim.log.levels.WARN)
    return
  end

  local line, col = unpack(vim.api.nvim_win_get_cursor(0))
  local indent = string.rep(" ", vim.fn.indent(line))
  local lines = vim.tbl_map(function(l)
    return indent .. l
  end, out)
  table.insert(lines, "")

  vim.api.nvim_win_set_cursor(0, { line + 1, 0 })
  vim.api.nvim_put(lines, "", false, true)
  vim.api.nvim_win_set_cursor(0, { line + #out, col + #lines[#lines] })
end

-- TypeScript 7 ships no tsserver or JS API, so ts_ls and vue_ls use the 6.x
-- install in mise when a project has no typescript of its own.
local tsserver_js = mise_install("npm-typescript", "node_modules/typescript/lib/tsserver.js")

local function disable_formatting(client)
  client.server_capabilities.documentFormattingProvider = false
  client.server_capabilities.documentRangeFormattingProvider = false
end

local servers = {
  clangd = {},
  pyright = {},
  rust_analyzer = {},
  bashls = {
    filetypes = { "sh", "zsh" },
  },
  lua_ls = {
    settings = {
      Lua = {
        completion = { callSnippet = "Replace" },
        diagnostics = { disable = { "missing-fields" } },
      },
    },
  },
  yamlls = {
    settings = {
      yaml = { keyOrdering = false },
    },
  },
  gopls = {
    root_dir = gopls_root_dir,
    on_attach = function(_, bufnr)
      vim.keymap.set("n", "<leader>er", iferr, { buffer = bufnr, desc = "Run iferr" })
      vim.keymap.set("n", "<leader>lat", "<cmd>GoAddTag<CR>", { buffer = bufnr, desc = "Add struct tags" })
    end,
  },
  -- lspconfig's before_init runs `go version -m` on golangci-lint to pick the
  -- v1 or v2 command, blocking for ~65ms. mise pins v2, which is the default.
  golangci_lint_ls = {
    before_init = function() end,
  },
  ts_ls = {
    filetypes = { "typescript", "javascript", "javascriptreact", "typescriptreact", "vue", "svelte" },
    init_options = {
      tsserver = { fallbackPath = tsserver_js },
      plugins = {
        {
          name = "@vue/typescript-plugin",
          location = mise_install("npm-vue-language-server", "node_modules/@vue/language-server") or "",
          languages = { "vue" },
        },
      },
    },
  },
  vue_ls = {
    -- The server's own typescript dependency resolves to 7.x.
    cmd = { "vue-language-server", "--stdio", tsserver_js and ("--tsdk=" .. vim.fs.dirname(tsserver_js)) or nil },
    on_attach = disable_formatting,
  },
  eslint = {
    settings = { packageManager = "pnpm" },
  },
  html = {
    init_options = {
      configurationSection = { "html", "css", "javascript" },
      embeddedLanguages = { css = true, javascript = true },
      provideFormatter = false,
    },
    on_attach = disable_formatting,
  },
  -- mise ships its own server. It ignores TOML files that are not mise
  -- config, so attaching to every toml buffer leaves Cargo.toml etc. alone.
  mise = vim.fn.executable("mise") == 1 and {
    cmd = { "mise", "lsp" },
    filetypes = { "toml" },
    root_markers = { "mise.toml", ".mise.toml", ".git" },
  } or nil,
}

local function on_lsp_attach(args)
  local function map(mode, lhs, rhs, desc)
    vim.keymap.set(mode, lhs, rhs, { buffer = args.buf, desc = desc })
  end
  local function jump(count)
    return function()
      vim.diagnostic.jump({ count = count, float = true })
    end
  end

  map("n", "K", function()
    vim.lsp.buf.hover({ border = "rounded" })
  end, "Show hover information")
  map("i", "<C-h>", function()
    vim.lsp.buf.signature_help({ border = "rounded" })
  end, "Show signature help")
  map("n", "<leader>le", jump(1), "Go to next diagnostic")
  map("n", "<leader>lE", jump(-1), "Go to previous diagnostic")
  map("n", "]d", jump(1), "Jump to next diagnostic")
  map("n", "[d", jump(-1), "Jump to previous diagnostic")
  map("n", "<leader>lx", vim.diagnostic.open_float, "Open diagnostic float")
  map("n", "<leader>lca", vim.lsp.buf.code_action, "Show code actions")
  map("n", "<leader>lr", vim.lsp.buf.rename, "Rename symbol")
  map("n", "<leader>lf", function()
    vim.lsp.buf.format({ async = true })
  end, "Format file")
  vim.api.nvim_buf_create_user_command(args.buf, "Fmt", function()
    vim.lsp.buf.format()
  end, { desc = "Format file" })
end

return {
  "neovim/nvim-lspconfig",
  event = { "BufReadPre", "BufNewFile" },
  dependencies = {
    { "j-hui/fidget.nvim", opts = {} },
    "saghen/blink.cmp",
  },
  config = function()
    for name, config in pairs(servers) do
      vim.lsp.config(name, config)
    end
    vim.lsp.enable(vim.tbl_keys(servers))

    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("haykot_lsp_attach", { clear = true }),
      callback = on_lsp_attach,
    })

    vim.diagnostic.config({
      severity_sort = true,
      float = { border = "rounded", source = false },
      underline = { severity = vim.diagnostic.severity.ERROR },
      signs = {
        text = {
          [vim.diagnostic.severity.ERROR] = "󰅚 ",
          [vim.diagnostic.severity.WARN] = "󰀪 ",
          [vim.diagnostic.severity.INFO] = "󰋽 ",
          [vim.diagnostic.severity.HINT] = "󰌶 ",
        },
      },
      virtual_text = {
        source = false,
        spacing = 2,
      },
    })
  end,
}
