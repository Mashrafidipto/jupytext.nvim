local M = {}

M.check = function()
  vim.health.start('jupytext.nvim')
  local jupytext_cmd = require('jupytext').get_option('jupytext')
  local ok, proc = pcall(function()
    return vim.system({ jupytext_cmd, '--version' }):wait()
  end)
  if ok and proc.code == 0 then
    vim.health.ok('jupytext is available (' .. jupytext_cmd .. ')')
  else
    vim.health.error(
      'jupytext is not available (' .. tostring(jupytext_cmd) .. ')',
      'Install jupytext via `pip install jupytext` or set opts.jupytext'
    )
  end

  local repl = require('jupytext.repl')
  local available = repl.available_languages()
  local names = vim.tbl_keys(available)
  table.sort(names)
  if #names > 0 then
    local parts = {}
    for _, lang in ipairs(names) do
      table.insert(parts, lang .. '=' .. available[lang])
    end
    vim.health.ok('Built-in terminal REPLs available: ' .. table.concat(parts, ', '))
  else
    vim.health.info('No built-in REPL executables found on PATH (configure opts.repl_commands)')
  end

  if vim.fn.executable('jupyter-console') == 1 then
    vim.health.ok('jupyter-console is available (fallback for any installed Jupyter kernel)')
  else
    vim.health.info('jupyter-console is not installed (optional fallback for extra Jupyter kernels)')
  end

  local has_render_md = pcall(require, 'render-markdown')
  if has_render_md then
    vim.health.ok('render-markdown.nvim is available (optional, for rendered markdown cells)')
  else
    vim.health.info(
      'render-markdown.nvim is not installed (optional; prettier markdown cell rendering)'
    )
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
