-- Only attach the Tailwind CSS language server to `.tsx` files.
-- (`.tsx` buffers have the `typescriptreact` filetype.)
return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        tailwindcss = {
          filetypes = { "typescriptreact" },
        },
      },
    },
  },
}
