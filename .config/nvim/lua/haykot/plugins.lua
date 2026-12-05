-- !Important: Leader key must be set before any plugins are loaded
local ensure_lazy = function()
  local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
  if not vim.uv.fs_stat(lazypath) then
    vim.fn.system({
      "git",
      "clone",
      "--filter=blob:none",
      "https://github.com/folke/lazy.nvim.git",
      "--branch=stable", -- latest stable release
      lazypath,
    })
  end
  vim.opt.rtp:prepend(lazypath)
end

ensure_lazy()

-- To use a local development version of diff-review, clone the repo to ~/dev/diff-review.
-- When that directory exists, lazy.nvim will load from it instead of the remote repo.
local local_path = vim.fn.expand("~/dev/diff-review")
local use_local = vim.uv.fs_stat(local_path) ~= nil

require("lazy").setup({
  -- Base Plugins
  "nvim-lua/plenary.nvim", -- Useful lua functions used by lots of plugins
  {
    "folke/tokyonight.nvim",
    lazy = false,
    priority = 1000,
    config = function()
      require("haykot.hive").setup()
    end,
  },
  {
    "colonyops/diff-review",
    dir = use_local and local_path or nil,
    name = "diff-review.nvim",
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
    },
    config = function()
      require("diff-review").setup()
    end,
  },
  {
    "catgoose/nvim-colorizer.lua",
    event = { "BufReadPre", "BufNewFile" },
    opts = {},
  },
  -- Auto Session Manager
  {
    priority = 100,
    "rmagatti/auto-session",
    cond = function()
      -- Don't load auto-session if disabled
      return vim.g.auto_session_enabled ~= false
    end,
    config = function()
      vim.o.sessionoptions = "blank,buffers,curdir,folds,help,tabpages,winsize,winpos,terminal,localoptions"

      require("auto-session").setup({
        bypass_save_filetypes = {
          "",
          "blank",
          "nofile",
          "dapui",
          "dap",
          "DiffReview",
        },
        log_level = "error",
        suppressed_dirs = { "~/", "~/code", "~/code/repos", "~/Downloads", "/" },
        pre_save_cmds = { "silent! DiffReviewClose" },
      })
    end,
  },

  {
    "folke/which-key.nvim",
    event = "VeryLazy",
    config = function()
      vim.o.timeout = true
      vim.o.timeoutlen = 300
      require("which-key").setup({})
    end,
  },

  require("haykot.plugs.treesitter"),
  require("haykot.plugs.lualine"),

  -- Lsp Stuff
  require("haykot.plugs.blink"),
  require("haykot.plugs.lsp"),
  require("haykot.plugs.conform"),

  require("haykot.plugs.dev-icons"),
  require("haykot.plugs.snacks"),

  -- Command line and message UI
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    dependencies = { "MunifTanjim/nui.nvim" },
    config = function()
      require("noice").setup({
        lsp = {
          -- fidget shows LSP progress.
          progress = { enabled = false },
          hover = { enabled = false },
          signature = { enabled = false },
        },
        presets = {
          command_palette = true,
          long_message_to_split = true,
        },
      })
    end,
  },

  {
    "ray-x/go.nvim",
    dependencies = {
      -- go.nvim's treesitter helpers (GoAddTag, GoFillStruct, ...) require it
      "ray-x/guihua.lua",
      "neovim/nvim-lspconfig",
      "nvim-treesitter/nvim-treesitter",
    },
    config = function()
      require("go").setup({
        tag_options = "",
        tag_transform = "camelcase",
        lsp_semantic_highlights = false,
        textobjects = false,
        dap_debug_keymap = true,
        icons = false,
      })

      -- disable sql colorizer
      -- https://github.com/ray-x/go.nvim/issues/360#issuecomment-2456754303
      vim.treesitter.query.set("go", "injections", "")
    end,
    ft = { "go", "gomod" },
    -- No build hook: go.nvim's installer puts @latest tools into GOBIN, which
    -- mise points at the Go toolchain's bin dir, ahead of the versions pinned
    -- in mise.dev.toml on PATH. Run :GoInstallBinaries by hand if needed.
    keys = {
      {
        "<leader>gdb",
        function()
          vim.api.nvim_command("silent! GoDebug")
        end,
        desc = "Start Go debugger",
      },
    },
  },

  -- Tabs
  {
    "akinsho/bufferline.nvim",
    version = "v4.*",
    event = "VeryLazy",
    dependencies = { "nvim-tree/nvim-web-devicons" },
    config = function()
      require("haykot.bufferline")
    end,
  },
  -- Git
  {
    "lewis6991/gitsigns.nvim",
    event = { "BufReadPre", "BufNewFile" },
    config = function()
      require("gitsigns").setup()
    end,
    keys = {
      {
        "<leader>gs",
        function()
          require("gitsigns").stage_hunk()
        end,
        desc = "stage or unstage hunk",
      },
      {
        "<leader>gt",
        function()
          require("gitsigns").preview_hunk()
        end,
        desc = "preview hunk",
      },
    },
  },
  {
    "grafana/vim-alloy",
    lazy = true,
    ft = { "alloy" },
  },
  {
    "mfussenegger/nvim-dap",
    dependencies = {
      {
        "rcarriga/nvim-dap-ui", -- UI for dap
        dependencies = {
          "nvim-neotest/nvim-nio",
        },
        config = function()
          local dapui = require("dapui")
          local dap = require("dap")

          dapui.setup({
            icons = { expanded = "▾", collapsed = "▸", current_frame = "*" },
          })

          -- Change breakpoint icons
          vim.api.nvim_set_hl(0, "DapBreak", { fg = "#e51400" })
          vim.api.nvim_set_hl(0, "DapStop", { fg = "#ffcc00" })
          local breakpoint_icons = {
            Breakpoint = "●",
            BreakpointCondition = "⊜",
            BreakpointRejected = "⊘",
            LogPoint = "◆",
            Stopped = "⭔",
          }
          for type, icon in pairs(breakpoint_icons) do
            local tp = "Dap" .. type
            local hl = (type == "Stopped") and "DapStop" or "DapBreak"
            vim.fn.sign_define(tp, { text = icon, texthl = hl })
          end

          local onend = function()
            dapui.close()

            -- go.nvim keeps its debug keymaps until the session is stopped.
            vim.api.nvim_command("silent! GoDebug -s")
          end

          dap.listeners.after.event_initialized["dapui_config"] = dapui.open
          dap.listeners.before.event_terminated["dapui_config"] = onend
          dap.listeners.before.event_exited["dapui_config"] = onend
        end,
      },
      "theHamsta/nvim-dap-virtual-text", -- Virtual text support
    },
    config = function()
      require("nvim-dap-virtual-text").setup({
        show_stop_reason = true,
        commented = false,
      })
    end,
    keys = {
      {
        "<leader>pt",
        function()
          require("dapui").toggle()
        end,
        desc = "Toggle debugger UI",
      },
      {
        "<leader>B",
        function()
          require("dap").toggle_breakpoint()
        end,
        desc = "Toggle breakpoint",
      },
    },
  },
}, {
  rocks = { enabled = false },
})
