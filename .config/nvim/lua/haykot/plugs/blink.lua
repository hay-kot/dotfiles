return {
  "saghen/blink.cmp",
  dependencies = {
    "rafamadriz/friendly-snippets",
  },
  -- A release tag, so blink can download its prebuilt fuzzy matcher.
  version = "1.*",
  -- On each start blink checks its prebuilt binary against the git tag and
  -- runs shasum on it, which blocks startup for ~25ms. Without a version
  -- file it loads the binary as a manual install and skips the check, so the
  -- check runs here instead, when lazy installs or updates blink. This uses
  -- blink 1.x internals: if they change, this build fails in :Lazy.
  build = function()
    local files = require("blink.cmp.fuzzy.download.files")
    -- A placeholder tag makes blink download the binary for the current tag.
    local f = assert(io.open(files.version_path, "w"))
    f:write("v0.0.0")
    f:close()

    local done, err = false, nil
    require("blink.cmp.fuzzy.download").ensure_downloaded(function(e)
      err, done = e, true
    end)
    vim.wait(120000, function()
      return done
    end, 100)
    assert(done, "blink.cmp: timed out downloading the prebuilt fuzzy matcher")
    assert(not err, err)
    os.remove(files.version_path)
  end,
  ---@module 'blink.cmp'
  ---@type blink.cmp.Config
  opts = {
    keymap = {
      ["<C-space>"] = { "show", "show_documentation", "hide_documentation" },
      ["<C-e>"] = { "hide", "fallback" },

      ["<Tab>"] = {
        function(cmp)
          if cmp.snippet_active() then
            return cmp.accept()
          else
            return cmp.select_and_accept()
          end
        end,
        "snippet_forward",
        "fallback",
      },
      ["<S-Tab>"] = { "snippet_backward", "fallback" },
      ["<S-CR>"] = { "accept" },

      ["<Up>"] = { "select_prev", "fallback" },
      ["<Down>"] = { "select_next", "fallback" },
      ["<C-p>"] = { "select_prev", "fallback_to_mappings" },
      ["<C-n>"] = { "select_next", "fallback_to_mappings" },

      ["<C-b>"] = { "scroll_documentation_up", "fallback" },
      ["<C-f>"] = { "scroll_documentation_down", "fallback" },

      ["<C-k>"] = { "show_signature", "hide_signature", "fallback" },
    },

    appearance = {
      nerd_font_variant = "mono",
    },

    completion = {
      documentation = { auto_show = true, auto_show_delay_ms = 200 },
      ghost_text = { enabled = false },
    },

    sources = {
      default = { "lsp", "path", "snippets", "buffer" },
    },

    fuzzy = { implementation = "prefer_rust_with_warning" },

    signature = {
      enabled = true,
    },
  },
  opts_extend = { "sources.default" },
}
