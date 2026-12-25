local M = {}

local MARKDOWN_FILETYPES = {
  markdown = true,
  quarto = true,
  rmd = true,
}

local tracked_buffers = {}
local registered_bufs = {}

local function normalize_language(lang)
  if not lang or lang == '' then
    return nil
  end
  lang = lang:lower()
  if lang:match('^ipython%d*$') or lang:match('^python%d*$') then
    return 'python'
  end
  return lang
end

local function get_kernel_language(bufnr, metadata)
  if metadata and metadata.kernelspec and metadata.kernelspec.language then
    return normalize_language(metadata.kernelspec.language)
  end
  local ok, yamldata = pcall(require('jupytext').get_yamldata, bufnr)
  if ok and yamldata then
    if
      yamldata.jupyter
      and yamldata.jupyter.kernelspec
      and yamldata.jupyter.kernelspec.language
    then
      return normalize_language(yamldata.jupyter.kernelspec.language)
    elseif yamldata.kernelspec and yamldata.kernelspec.language then
      return normalize_language(yamldata.kernelspec.language)
    end
  end
  return nil
end

local function parse_fence_language(info, bufnr, metadata)
  local trimmed = vim.trim(info or '')
  local lang = nil

  -- MyST directive: ```{code-cell} ipython3
  local directive, rest = trimmed:match('^{%s*([%w_%-]+)%s*}%s*(.*)$')
  if directive then
    if directive == 'code-cell' then
      lang = rest:match('^([%w_%-+]+)')
    else
      lang = directive
    end
  else
    -- Quarto / RMarkdown chunk header: ```{python, echo=FALSE}
    local chunk_lang = trimmed:match('^{%s*([%w_%-]+)')
    if chunk_lang then
      lang = chunk_lang
    else
      -- Standard Markdown fenced block: ```python
      lang = trimmed:match('^([%w_%-+]+)')
    end
  end

  return normalize_language(lang) or get_kernel_language(bufnr, metadata)
end

local function strip_indent(line, indent_len)
  if indent_len == 0 then
    return line
  end
  local leading = line:match('^(%s*)')
  local remove = math.min(#leading, indent_len)
  return line:sub(remove + 1)
end

function M.extract_fenced_block(lines, row, bufnr, metadata)
  local open_idx = nil
  local fence_char = nil
  local fence_len = 0
  local fence_indent = ''
  local fence_info = ''

  for i, line in ipairs(lines) do
    if not open_idx then
      local indent, fence, info = line:match('^(%s*)(```+)(.*)$')
      if not fence then
        indent, fence, info = line:match('^(%s*)(~~~+)(.*)$')
      end
      if fence then
        local char = fence:sub(1, 1)
        if not (char == '`' and info:find('`', 1, true)) then
          open_idx = i
          fence_char = char
          fence_len = #fence
          fence_indent = indent
          fence_info = info
        end
      end
    else
      local closing = line:match('^%s*(' .. fence_char .. '+)%s*$')
      if closing and #closing >= fence_len then
        if row >= open_idx and row <= i then
          local block_lines = {}
          for j = open_idx + 1, i - 1 do
            table.insert(block_lines, strip_indent(lines[j], #fence_indent))
          end
          return {
            lines = block_lines,
            lang = parse_fence_language(fence_info, bufnr, metadata),
            start_line = open_idx + 1,
            end_line = i - 1,
          }
        end
        open_idx = nil
      end
    end
  end

  if open_idx and row >= open_idx then
    return nil, 'Unclosed code block'
  end
  return nil, 'Cursor is not inside a code block'
end

local function is_percent_marker(line)
  return line:match('^%s*#%s*%%%%')
    or line:match('^%s*//%s*%%%%')
    or line:match('^%s*%%%s*%%%%')
    or line:match('^%s*%-%-%s*%%%%')
end

function M.extract_percent_block(lines, row, bufnr, metadata)
  local start_marker = nil
  for i = row, 1, -1 do
    if is_percent_marker(lines[i]) then
      start_marker = i
      break
    end
  end
  if not start_marker then
    return nil, 'Cursor is not inside a code cell'
  end

  local header = lines[start_marker]:lower()
  if header:find('%[markdown%]') or header:find('%[raw%]') then
    return nil, 'Cursor is not inside a code cell'
  end

  local end_line = #lines
  for i = row + 1, #lines do
    if is_percent_marker(lines[i]) then
      end_line = i - 1
      break
    end
  end

  local block_lines = {}
  local start_line = start_marker + 1
  for i = start_line, end_line do
    table.insert(block_lines, lines[i])
  end

  local lang = get_kernel_language(bufnr, metadata) or normalize_language(vim.bo[bufnr].filetype)
  return {
    lines = block_lines,
    lang = lang,
    start_line = start_line,
    end_line = end_line,
  }
end

function M.get_code_block(bufnr, row, metadata)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  row = row or vim.api.nvim_win_get_cursor(0)[1]
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local ft = vim.bo[bufnr].filetype

  if MARKDOWN_FILETYPES[ft] then
    return M.extract_fenced_block(lines, row, bufnr, metadata)
  end

  local block, err = M.extract_percent_block(lines, row, bufnr, metadata)
  if block then
    return block
  end
  return nil, err
end

local function is_blank_block(lines)
  for _, line in ipairs(lines) do
    if line:match('%S') then
      return false
    end
  end
  return true
end

local function is_python_block_continuation(line)
  local keywords = { 'elif', 'else', 'except', 'finally' }
  for _, kw in ipairs(keywords) do
    if line:match('^' .. kw .. '[%s:]') or line:match('^' .. kw .. '$') then
      return true
    end
  end
  return line:sub(1, 1) == '#' or line:match('^[%)%]%}]') ~= nil
end

local function update_triple_quote_state(line, quote)
  local i = 1
  local len = #line
  local single_quote = nil

  while i <= len do
    local ch = line:sub(i, i)
    if quote then
      if ch == '\\' then
        i = i + 2
      elseif line:sub(i, i + 2) == quote then
        quote = nil
        i = i + 3
      else
        i = i + 1
      end
    elseif single_quote then
      if ch == '\\' then
        i = i + 2
      elseif ch == single_quote then
        single_quote = nil
        i = i + 1
      else
        i = i + 1
      end
    elseif ch == '#' then
      break
    else
      local triple = line:sub(i, i + 2)
      if triple == '"""' or triple == "'''" then
        quote = triple
        i = i + 3
      elseif ch == '"' or ch == "'" then
        single_quote = ch
        i = i + 1
      else
        i = i + 1
      end
    end
  end

  return quote
end

function M.normalize_python_lines(lines)
  local result = {}
  local triple_quote = nil
  local indent_open = false

  for _, line in ipairs(lines) do
    if triple_quote then
      table.insert(result, line)
      triple_quote = update_triple_quote_state(line, triple_quote)
    elseif line:match('%S') then
      local is_indented = line:match('^%s') ~= nil
      if indent_open and not is_indented and not is_python_block_continuation(line) then
        table.insert(result, '')
        indent_open = false
      end
      if is_indented then
        indent_open = true
      end
      table.insert(result, line)
      triple_quote = update_triple_quote_state(line, triple_quote)
    end
  end

  if indent_open and #result > 0 then
    table.insert(result, '')
  end

  return result
end

local function has_iron_formatter(lang, bufnr)
  local meta = bufnr and vim.api.nvim_buf_is_valid(bufnr) and vim.b[bufnr].repl or nil
  if meta and type(meta) == 'table' and meta.repldef then
    return meta.repldef.format ~= nil
  end
  local ok, cfg = pcall(require, 'iron.config')
  if not ok or type(cfg) ~= 'table' or type(cfg.repl_definition) ~= 'table' then
    return false
  end
  local ok_def, repldef = pcall(function()
    return cfg.repl_definition[lang]
  end)
  return ok_def and type(repldef) == 'table' and repldef.format ~= nil
end

local function get_repl_meta(lang, bufnr)
  if bufnr and vim.api.nvim_buf_is_valid(bufnr) then
    local attached = vim.b[bufnr].repl
    if type(attached) == 'table' then
      return attached
    end
  end
  local ok_state, iron_state = pcall(require, 'iron.state')
  if ok_state and type(iron_state) == 'table' and type(iron_state.get_repl) == 'function' then
    local ok_meta, meta = pcall(iron_state.get_repl, lang)
    if ok_meta and type(meta) == 'table' then
      return meta
    end
  end
  return nil
end

local function close_repl_meta(meta)
  if type(meta) ~= 'table' then
    return
  end
  if type(meta.job) == 'number' and meta.job > 0 then
    pcall(vim.fn.jobstop, meta.job)
  end
  local repl_buf = meta.bufnr
  if type(repl_buf) == 'number' and vim.api.nvim_buf_is_valid(repl_buf) then
    for _, win in ipairs(vim.fn.win_findbuf(repl_buf)) do
      if vim.api.nvim_win_is_valid(win) and #vim.api.nvim_tabpage_list_wins(0) > 1 then
        pcall(vim.api.nvim_win_close, win, true)
      end
    end
    if vim.api.nvim_buf_is_valid(repl_buf) then
      pcall(vim.api.nvim_buf_delete, repl_buf, { force = true })
    end
  end
end

local function is_lang_still_in_use(lang, closing_bufnr)
  for other_buf, langs in pairs(tracked_buffers) do
    if other_buf ~= closing_bufnr and vim.api.nvim_buf_is_valid(other_buf) and langs[lang] then
      return true
    end
  end
  for _, other_buf in ipairs(vim.api.nvim_list_bufs()) do
    if
      other_buf ~= closing_bufnr
      and vim.api.nvim_buf_is_loaded(other_buf)
      and vim.bo[other_buf].buflisted
      and vim.bo[other_buf].filetype == lang
    then
      return true
    end
  end
  return false
end

local function get_tracked_repl_bufs(bufnr)
  local repl_bufs = {}
  local langs = tracked_buffers[bufnr]
  if not langs then
    return repl_bufs
  end
  for lang, entry in pairs(langs) do
    local meta = type(entry) == 'table' and entry or get_repl_meta(lang, bufnr)
    if type(meta) == 'table' and type(meta.bufnr) == 'number' then
      repl_bufs[meta.bufnr] = meta
    end
  end
  return repl_bufs
end

function M.cleanup_buffer(bufnr)
  local langs = tracked_buffers[bufnr]
  tracked_buffers[bufnr] = nil
  registered_bufs[bufnr] = nil
  pcall(vim.api.nvim_del_augroup_by_name, 'JupytextIronClose' .. bufnr)
  if not langs then
    return
  end
  for lang, entry in pairs(langs) do
    if not is_lang_still_in_use(lang, bufnr) then
      local meta = type(entry) == 'table' and entry or get_repl_meta(lang, bufnr)
      close_repl_meta(meta)
    end
  end
end

local function on_quit_pre(bufnr)
  local repl_bufs = get_tracked_repl_bufs(bufnr)
  if next(repl_bufs) == nil then
    return
  end
  local cur_win = vim.api.nvim_get_current_win()
  local other_wins = {}
  local has_tracked_repl_win = false
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local cfg = vim.api.nvim_win_get_config(win)
    if win ~= cur_win and (cfg.relative == nil or cfg.relative == '') then
      local win_buf = vim.api.nvim_win_get_buf(win)
      if repl_bufs[win_buf] then
        has_tracked_repl_win = true
        table.insert(other_wins, repl_bufs[win_buf])
      else
        return
      end
    end
  end
  if has_tracked_repl_win then
    for _, meta in ipairs(other_wins) do
      close_repl_meta(meta)
    end
  end
end

local function track_buffer(bufnr, lang)
  local ok_jp, jp = pcall(require, 'jupytext')
  if ok_jp and not jp.get_option('iron_auto_close', bufnr) then
    return
  end
  local meta = get_repl_meta(lang, bufnr)
  tracked_buffers[bufnr] = tracked_buffers[bufnr] or {}
  tracked_buffers[bufnr][lang] = meta or true
  if registered_bufs[bufnr] then
    return
  end
  registered_bufs[bufnr] = true
  local augroup = vim.api.nvim_create_augroup('JupytextIronClose' .. bufnr, { clear = true })
  vim.api.nvim_create_autocmd('QuitPre', {
    group = augroup,
    buffer = bufnr,
    desc = 'Close tracked iron.nvim REPL when quitting the last notebook window',
    callback = function()
      on_quit_pre(bufnr)
    end,
  })
  vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
    group = augroup,
    buffer = bufnr,
    desc = 'Close tracked iron.nvim REPL when closing the notebook buffer',
    callback = function()
      M.cleanup_buffer(bufnr)
    end,
  })
end

function M.send_block(bufnr, metadata)
  local ok, iron = pcall(require, 'iron.core')
  if not ok then
    vim.notify(
      'iron.nvim is required to send code blocks. Install Vigemus/iron.nvim as an optional dependency.',
      vim.log.levels.ERROR
    )
    return false
  end

  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local block, err = M.get_code_block(bufnr, row, metadata)
  if not block then
    vim.notify(err or 'Cursor is not inside a code block', vim.log.levels.WARN)
    return false
  end

  if is_blank_block(block.lines) then
    vim.notify('Code block is empty', vim.log.levels.WARN)
    return false
  end

  if not block.lang or block.lang == '' then
    vim.notify('Could not determine language for code block', vim.log.levels.ERROR)
    return false
  end

  local lines = block.lines
  if block.lang == 'python' and not has_iron_formatter(block.lang, bufnr) then
    lines = M.normalize_python_lines(lines)
  end

  local send_ok, send_err = pcall(iron.send, block.lang, lines)
  if not send_ok then
    vim.notify(tostring(send_err), vim.log.levels.ERROR)
    return false
  end

  track_buffer(bufnr, block.lang)
  return true
end

return M
