-- GitHub Copilot inline suggestions (ghost text), replacing Codeium/windsurf.vim
-- (Codeium discontinued third-party editor access in November 2026).
-- First use: run `:Copilot auth` once to sign in with GitHub.
-- Off by default: nothing loads until <leader>ac (or a `:Copilot` command).
-- <leader>ac then toggles it; disabling stops the language server (frees RAM).
local function toggle()
  if not package.loaded["copilot"] then
    -- First use: loading the plugin runs setup, which enables it.
    require("lazy").load({ plugins = { "copilot.lua" } })
    vim.notify("Copilot enabled", vim.log.levels.INFO)
    return
  end
  local command = require("copilot.command")
  if require("copilot.client").is_disabled() then
    command.enable()
    vim.notify("Copilot enabled", vim.log.levels.INFO)
  else
    command.disable()
    vim.notify("Copilot disabled", vim.log.levels.INFO)
  end
end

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
    init = function()
      -- Defined in init (not `keys`) so the mapping exists without loading the plugin.
      vim.keymap.set("n", "<leader>ac", toggle, { desc = "Copilot: toggle" })
    end,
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
