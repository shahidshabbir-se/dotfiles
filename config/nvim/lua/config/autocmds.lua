vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI" }, {
  command = "checktime",
})

-- Expose available Neovim split directions in the OSC title so Windows Rex
-- can jump out of edge splits directly without spawning rex.exe from WSL.
local function update_rex_title()
  local dirs = ""
  if vim.api.nvim_win_get_config(0).relative ~= "" then
    dirs = "hjkl"
  else
    local cur = vim.fn.winnr()
    for _, d in ipairs({ "h", "j", "k", "l" }) do
      if vim.fn.winnr(d) ~= cur then
        dirs = dirs .. d
      end
    end
  end
  vim.opt.titlestring = "%t - Nvim[" .. dirs .. "]"
end

vim.api.nvim_create_autocmd({ "VimEnter", "WinEnter", "WinNew", "WinClosed", "BufEnter", "VimResized" }, {
  callback = function()
    vim.schedule(update_rex_title)
  end,
})
update_rex_title()
