local prettier_configs = {
  ".prettierrc",
  ".prettierrc.json",
  ".prettierrc.json5",
  ".prettierrc.yaml",
  ".prettierrc.yml",
  ".prettierrc.toml",
  ".prettierrc.js",
  ".prettierrc.cjs",
  ".prettierrc.mjs",
  ".prettierrc.ts",
  ".prettierrc.cts",
  ".prettierrc.mts",
  "prettier.config.js",
  "prettier.config.cjs",
  "prettier.config.mjs",
  "prettier.config.ts",
  "prettier.config.cts",
  "prettier.config.mts",
}
local eslint_configs = {
  "eslint.config.js",
  "eslint.config.cjs",
  "eslint.config.mjs",
  "eslint.config.ts",
  "eslint.config.cts",
  "eslint.config.mts",
  ".eslintrc",
  ".eslintrc.js",
  ".eslintrc.cjs",
  ".eslintrc.json",
  ".eslintrc.yaml",
  ".eslintrc.yml",
}

-- Prettier can also be configured through a "prettier" key in package.json.
local function has_prettier_config(dirname)
  if vim.fs.root(dirname, prettier_configs) then
    return true
  end
  local pkg = vim.fs.find("package.json", { path = dirname, upward = true })[1]
  if not pkg then
    return false
  end
  local ok, decoded = pcall(vim.json.decode, table.concat(vim.fn.readfile(pkg), "\n"))
  return ok and type(decoded) == "table" and decoded.prettier ~= nil
end

local prettier_filetypes = {
  "css",
  "graphql",
  "html",
  "javascript",
  "javascriptreact",
  "json",
  "json5",
  "jsonc",
  "less",
  "markdown",
  "scss",
  "svelte",
  "typescript",
  "typescriptreact",
  "vue",
  "yaml",
}

local function format_buffer(opts)
  require("conform").format(vim.tbl_extend("force", { lsp_format = "fallback" }, opts or {}))
end

return {
  "stevearc/conform.nvim",
  cmd = { "ConformInfo", "Fmt" },
  keys = {
    {
      "<leader>lf",
      function()
        format_buffer({ async = true })
      end,
      desc = "Format file",
    },
  },
  config = function()
    -- Work uses plain gofmt, which goimports already applies.
    local go = { "goimports" }
    if require("haykot.lib.features").enabled("gofumpt", false) then
      go = { "goimports", "gofumpt" }
    end

    local formatters_by_ft = {
      go = go,
      lua = { "stylua" },
      sql = { "sleek" },
    }
    for _, ft in ipairs(prettier_filetypes) do
      formatters_by_ft[ft] = { "prettier" }
    end

    require("conform").setup({
      formatters_by_ft = formatters_by_ft,
      formatters = {
        -- Projects with an eslint config and no prettier config format
        -- through the eslint language server instead.
        prettier = {
          condition = function(_, ctx)
            return has_prettier_config(ctx.dirname) or vim.fs.root(ctx.dirname, eslint_configs) == nil
          end,
        },
        sleek = {
          command = "sleek",
          stdin = true,
        },
      },
    })

    vim.api.nvim_create_user_command("Fmt", function()
      format_buffer()
    end, { desc = "Format file" })
  end,
}
