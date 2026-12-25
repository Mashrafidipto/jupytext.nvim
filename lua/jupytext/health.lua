local M = {}

M.check = function()
  vim.health.start('jupytext.nvim')
  local proc = vim.system({ 'jupytext', '--version' }):wait()
  if proc.code == 0 then
    vim.health.ok('jupytext is available')
  else
    vim.health.error('Jupytext is not available', 'Install jupytext via `pip install jupytext`')
  end

  local has_iron = pcall(require, 'iron.core')
  if has_iron then
    vim.health.ok('iron.nvim is available (optional, for sending code blocks)')
  else
    vim.health.info('iron.nvim is not installed (optional; required for iron_send_block)')
  end

  local image = require('jupytext.image')
  if not image.is_available() then
    vim.health.info('vim.ui.img is not available (requires Neovim 0.13+; optional for images)')
  elseif image.is_supported() then
    vim.health.ok('vim.ui.img is supported (optional, for inline PNG images)')
  else
    vim.health.info(
      'vim.ui.img is available, but this terminal did not report Kitty graphics support'
    )
  end
end

return M
