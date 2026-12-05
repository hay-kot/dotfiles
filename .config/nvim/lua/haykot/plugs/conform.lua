local prettier_configs = { ".prettierrc", ".prettierrc.js", ".prettierrc.json" }
local eslint_configs = { ".eslint.json", ".eslintrc.js", ".eslintrc" }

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
            return vim.fs.root(ctx.dirname, prettier_configs) ~= nil or vim.fs.root(ctx.dirname, eslint_configs) == nil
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
