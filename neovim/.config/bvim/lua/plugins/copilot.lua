-- GitHub Copilot inline suggestions (ghost text), replacing Codeium/windsurf.vim
-- (Codeium discontinued third-party editor access in November 2026).
-- First use: run `:Copilot auth` once to sign in with GitHub.
-- Lazy-loaded on InsertEnter so the Node-based language server only starts
-- when you actually start typing.
local function suggestion()
  return require("copilot.suggestion")
end

-- Accept the suggestion if one is showing, otherwise send the key as usual.
local function accept_or(key)
  return function()
    if suggestion().is_visible() then
      suggestion().accept()
      return ""
    end
    return key
  end
end

return {
  {
    "zbirenbaum/copilot.lua",
    cmd = "Copilot",
    event = "InsertEnter",
    opts = {
      panel = { enabled = false },
      suggestion = {
        enabled = true,
        auto_trigger = true,
        hide_during_completion = true,
        keymap = {
          accept = "<C-g>",
          accept_word = false,
          accept_line = false,
          next = "<C-;>",
          prev = "<C-,>",
          dismiss = "<C-x>",
        },
      },
      -- Copilot's defaults disable markdown; enable it (obsidian notes).
      filetypes = { markdown = true },
    },
    config = function(_, opts)
      require("copilot").setup(opts)

      vim.keymap.set("i", "<S-Tab>", accept_or("<S-Tab>"), { expr = true, replace_keycodes = true, silent = true })
      -- Shift-Right accepts only at end of line; elsewhere it moves right.
      vim.keymap.set("i", "<S-Right>", function()
        if vim.fn.col(".") == vim.fn.col("$") then
          return accept_or("<Right>")()
        end
        return "<Right>"
      end, { expr = true, replace_keycodes = true, silent = true })
    end,
  },
}
