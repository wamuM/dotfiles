local is_nixos = vim.fn.filereadable("/etc/NIXOS") == 1
return {
    { "mason-org/mason.nvim", enabled = not is_nixos, opts={},},
    { "mason-org/mason-lspconfig.nvim", enabled = not is_nixos, 
      opts = {},
      dependencies = {"mason-org/mason.nvim", "neovim/nvim-lspconfig"},
    },

    { 'neovim/nvim-lspconfig',
      config = function()
            vim.lsp.enable({ 
                -- "hls", -- haskell-tools.nvim manages this
                "pyright",
            })
      end,
    },


    {
        "folke/lazydev.nvim",
        ft = "lua", -- only load on lua files
        opts = {
            library = {
                { path = "${3rd}/luv/library", words = { "vim%.uv" } },
            },
        },
    },

    { -- optional cmp completion source for require statements and module annotations
        "hrsh7th/nvim-cmp",
        opts = function(_, opts)
            opts.sources = opts.sources or {}
            table.insert(opts.sources, {
                name = "lazydev",
                group_index = 0, -- set group index to 0 to skip loading LuaLS completions
            })
        end,
    },
}
