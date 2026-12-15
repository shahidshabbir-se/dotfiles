return {
  "ahmedkhalf/project.nvim",
  opts = function(_, opts)
    opts.manual_mode = false
    -- project.nvim calls vim.lsp.buf_get_clients(), removed in Neovim 0.12+
    local project = require("project_nvim.project")
    local config = require("project_nvim.config")
    project.find_lsp_root = function()
      local buf_ft = vim.bo[0].filetype
      for _, client in ipairs(vim.lsp.get_clients({ bufnr = 0 })) do
        local filetypes = client.config.filetypes
        if
          filetypes
          and vim.tbl_contains(filetypes, buf_ft)
          and not vim.tbl_contains(config.options.ignore_lsp, client.name)
        then
          return client.root_dir or client.config.root_dir, client.name
        end
      end
    end
  end,
}
