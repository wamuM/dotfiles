return {
  {
    "mrcjkb/haskell-tools.nvim",
    version = "^10",
    lazy = false,
    dependencies = {
      "mfussenegger/nvim-dap",
    },
    init = function()
      vim.g.haskell_tools = {
        hls = {
          on_attach = function(client, bufnr, ht)
            local opts = { noremap = true, silent = true, buffer = bufnr }

            vim.keymap.set("n", "<leader>rr", ht.repl.toggle, vim.tbl_extend("force", opts, { desc = "Toggle Haskell REPL" }))
            vim.keymap.set("n", "<leader>rf", function()
              ht.repl.toggle(vim.api.nvim_buf_get_name(0))
            end, vim.tbl_extend("force", opts, { desc = "Toggle REPL for current file" }))
            vim.keymap.set("n", "<leader>rl", ht.repl.reload, vim.tbl_extend("force", opts, { desc = "Reload REPL" }))
            vim.keymap.set("n", "<leader>rq", ht.repl.quit, vim.tbl_extend("force", opts, { desc = "Quit REPL" }))
            vim.keymap.set("n", "<leader>hs", ht.hoogle.hoogle_signature, vim.tbl_extend("force", opts, { desc = "Hoogle signature search" }))
          end,
        },
      }
    end,
    config = function()
      local dap = require("dap")

      dap.adapters.haskell = {
        type = "executable",
        command = "haskell-debug-adapter",
        args = { "--hackage-version=0.0.33.0" },
      }
    dap.configurations.haskell = {
    {
        type = "haskell",
        request = "launch",
        name = "Debug current file",
        workspace = "${fileDirname}",
        startup = "${file}",
        stopOnEntry = true,
        logFile = vim.fn.stdpath("data") .. "/haskell-dap.log",
        logLevel = "DEBUG",
        ghciEnv = {
          NIX_GHC_LIBDIR = vim.fn.trim(vim.fn.system("ghc --print-libdir")),
        },
        ghciPrompt = "H>>= ",
        ghciInitialPrompt = "ghci> ",
        ghciCmd = "ghci-dap --interactive -i${fileDirname}",
    },
    }
    end,
  },
}
