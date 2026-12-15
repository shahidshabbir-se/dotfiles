local map = vim.keymap.set

map("n", "<C-a>", "ggVG$", { desc = "Select all in NORMAL mode" })
map("v", "<C-a>", "<Esc>ggVG$", { desc = "Select all in VISUAL mode" })
map("i", "<C-a>", "<Esc>ggVG$", { desc = "Select all in INSERT mode" })
map("n", ";", ":", { desc = "CMD enter command mode" })
map("n", "<C-s>", ":w<CR>", { desc = "Save file in NORMAL mode" })
map("v", "<C-s>", "<Esc>:w<CR>", { desc = "Save file in VISUAL mode" })
map("i", "<C-s>", "<Esc>:w<CR>", { desc = "Save file in INSERT mode" })
map("n", "<esc>", ":nohlsearch<CR><CR>", { noremap = true, silent = true })
map("n", "<leader>ll", ":Lazy<CR>", { noremap = true, silent = true })
map("n", "<leader>l", "", { noremap = true, silent = true })
map("n", "<leader>lm", ":Mason<CR>", { noremap = true, silent = true })
map("n", "<leader>le", ":LazyExtras<CR>", { noremap = true, silent = true })

map("n", "<leader>lc", function()
  local pos = vim.api.nvim_win_get_cursor(0)
  local bufnr = vim.api.nvim_get_current_buf()
  local diagnostics = vim.diagnostic.get(bufnr, { lnum = pos[1] - 1 })

  if diagnostics and #diagnostics > 0 then
    local msg = diagnostics[1].message
    vim.fn.setreg("+", msg)
    vim.notify(" Copied: " .. msg, vim.log.levels.INFO, { title = "LSP Diagnostic" })
  else
    vim.notify("No diagnostic under cursor", vim.log.levels.WARN, { title = "LSP Diagnostic" })
  end
end, { desc = "Copy LSP diagnostic under cursor" })

map("n", "<leader>hs", ":split<CR>", { desc = "Horizontal split" })
map("n", "<leader>vs", ":vsplit<CR>", { desc = "Vertical split" })

vim.keymap.set("n", "K", function()
  vim.lsp.buf.hover({
    border = "rounded",
    title = " Docs ",
  })
end)

-- Smart text objects for quotes
local function smart_quote(inner)
  return function()
    -- Grab character under cursor
    local c = vim.fn.getline("."):sub(vim.fn.col("."), vim.fn.col("."))
    -- Candidates: double, single, backtick
    local quotes = { '"', "'", "`" }

    -- If cursor is on a quote, use that
    for _, q in ipairs(quotes) do
      if c == q then
        return (inner and "i" or "a") .. q
      end
    end

    -- Otherwise, look backwards for nearest quote on this line
    local line = vim.fn.getline(".")
    local col = vim.fn.col(".")
    local left = line:sub(1, col)
    local found = left:match("[\"'`][^\"'`]*$")
    if found then
      local q = found:sub(1, 1)
      return (inner and "i" or "a") .. q
    end

    -- Fallback: double quotes
    return (inner and 'i"' or 'a"')
  end
end

map({ "o", "x" }, "iq", smart_quote(true), { expr = true })
map({ "o", "x" }, "aq", smart_quote(false), { expr = true })

-- Rex, Herdr & Tmux pane / window navigation
local function navigate(dir, wincmd)
  return function()
    -- tmux can inherit Herdr's environment; let its plugin handle Vim splits and pane edges.
    if vim.env.TMUX and vim.env.TMUX ~= "" then
      local tmux_dir = { left = "Left", down = "Down", up = "Up", right = "Right" }
      vim.cmd("TmuxNavigate" .. tmux_dir[dir])
      return
    end

    local cur_win = vim.api.nvim_get_current_win()
    vim.cmd("wincmd " .. wincmd)

    if vim.api.nvim_get_current_win() == cur_win then
      local rex = vim.fn.exepath("rex")
      if rex == "" and vim.env.WSL_DISTRO_NAME then
        rex = vim.fn.exepath("rex.exe")
      end
      if (vim.env.REX_BLOCK or vim.env.REX_SESSION) and rex ~= "" then
        vim.system({ rex, "focus", dir }, { text = true }, function(result)
          if result.code ~= 0 then
            vim.schedule(function()
              vim.notify("Rex pane navigation failed: " .. vim.trim(result.stderr or ""), vim.log.levels.WARN)
            end)
          end
        end)
      elseif vim.env.HERDR_PANE_ID and vim.env.HERDR_PANE_ID ~= "" then
        local herdr = vim.env.HERDR_BIN_PATH
        if not herdr or herdr == "" then
          herdr = "herdr"
        end
        vim.fn.system({ herdr, "pane", "focus", "--direction", dir, "--pane", vim.env.HERDR_PANE_ID })
      end
    end
  end
end

map({ "n", "t" }, "<C-h>", navigate("left", "h"), { desc = "Navigate Left (Vim/Herdr/Tmux)" })
map({ "n", "t" }, "<C-j>", navigate("down", "j"), { desc = "Navigate Down (Vim/Herdr/Tmux)" })
map({ "n", "t" }, "<C-k>", navigate("up", "k"), { desc = "Navigate Up (Vim/Herdr/Tmux)" })
map({ "n", "t" }, "<C-l>", navigate("right", "l"), { desc = "Navigate Right (Vim/Herdr/Tmux)" })
map({ "n", "t" }, "<C-\\>", function()
  if vim.env.TMUX and vim.env.TMUX ~= "" then
    local ok = pcall(vim.cmd, "TmuxNavigatePrevious")
    if not ok then
      vim.fn.system({ "tmux", "select-pane", "-l" })
    end
  else
    vim.cmd("wincmd p")
  end
end, { desc = "Navigate Previous (Vim/Tmux)" })
