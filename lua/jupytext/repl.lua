local M = {}

local MARKDOWN_FILETYPES = {
  markdown = true,
  quarto = true,
  rmd = true,
}

local LANGUAGE_ALIASES = {
  py = 'python',
  py2 = 'python',
  py3 = 'python',
  jl = 'julia',
  rstats = 'r',
  rscript = 'r',
  js = 'javascript',
  mjs = 'javascript',
  cjs = 'javascript',
  jsx = 'javascript',
  node = 'javascript',
  nodejs = 'javascript',
  ts = 'typescript',
  mts = 'typescript',
  cts = 'typescript',
  tsx = 'typescript',
  rb = 'ruby',
  rs = 'rust',
  golang = 'go',
  ['c++'] = 'cpp',
  cxx = 'cpp',
  cc = 'cpp',
  cs = 'csharp',
  ['c#'] = 'csharp',
  fs = 'fsharp',
  ['f#'] = 'fsharp',
  bash = 'sh',
  shell = 'sh',
  posix = 'sh',
  kt = 'kotlin',
  sc = 'scala',
  hs = 'haskell',
  ml = 'ocaml',
  ex = 'elixir',
  exs = 'elixir',
  erl = 'erlang',
  clj = 'clojure',
  cljs = 'clojure',
  cljc = 'clojure',
  edn = 'clojure',
  scm = 'scheme',
  rkt = 'racket',
  cl = 'lisp',
  ['common-lisp'] = 'lisp',
  commonlisp = 'lisp',
  pl = 'perl',
  ps1 = 'powershell',
  pwsh = 'powershell',
  m = 'octave',
  matlab = 'octave',
  sqlite = 'sql',
  sqlite3 = 'sql',
  swipl = 'prolog',
  fth = 'forth',
  tclsh = 'tcl',
  lean4 = 'lean',
  mma = 'wolfram',
  mathematica = 'wolfram',
  wl = 'wolfram',
  f90 = 'fortran',
  f95 = 'fortran',
  f03 = 'fortran',
  fnl = 'fennel',
}

local DEFAULT_REPL_COMMANDS = {
  python = {
    { cmd = { 'ipython', '--no-autoindent', '--no-confirm-exit' }, send_mode = 'bracketed' },
    { cmd = { 'ptipython' }, send_mode = 'bracketed' },
    { cmd = { 'ptpython' }, send_mode = 'bracketed' },
    { cmd = { 'python3' }, env = { PYTHON_BASIC_REPL = '1' }, send_mode = 'python_normalized' },
    { cmd = { 'python' }, env = { PYTHON_BASIC_REPL = '1' }, send_mode = 'python_normalized' },
  },
  julia = { { cmd = { 'julia', '-q' } } },
  r = { { cmd = { 'radian' } }, { cmd = { 'R', '--quiet', '--no-save' } } },
  javascript = {
    { cmd = { 'deno', 'repl' } },
    { cmd = { 'bun', 'repl' } },
    { cmd = { 'node' } },
  },
  typescript = {
    { cmd = { 'deno', 'repl' } },
    { cmd = { 'bun', 'repl' } },
    { cmd = { 'ts-node' } },
  },
  ruby = { { cmd = { 'pry' } }, { cmd = { 'irb' } } },
  lua = { { cmd = { 'lua' } }, { cmd = { 'luajit' } } },
  sh = { { cmd = { 'bash' } }, { cmd = { 'sh' } } },
  zsh = { { cmd = { 'zsh' } } },
  fish = { { cmd = { 'fish' } } },
  csh = { { cmd = { 'csh' } } },
  tcsh = { { cmd = { 'tcsh' } } },
  powershell = { { cmd = { 'pwsh' } }, { cmd = { 'powershell' } } },
  rust = { { cmd = { 'evcxr' } } },
  go = { { cmd = { 'gore' } }, { cmd = { 'yaegi' } } },
  c = { { cmd = { 'cling' } } },
  cpp = { { cmd = { 'cling' } } },
  csharp = { { cmd = { 'csharp' } }, { cmd = { 'dotnet-script' } } },
  fsharp = { { cmd = { 'dotnet', 'fsi' } }, { cmd = { 'fsi' } } },
  java = { { cmd = { 'jshell' } } },
  kotlin = { { cmd = { 'kotlinc' } } },
  scala = { { cmd = { 'scala' } }, { cmd = { 'amm' } } },
  groovy = { { cmd = { 'groovysh' } } },
  haskell = { { cmd = { 'ghci' } } },
  ocaml = { { cmd = { 'utop' } }, { cmd = { 'ocaml' } } },
  elixir = { { cmd = { 'iex' } } },
  erlang = { { cmd = { 'erl' } } },
  clojure = { { cmd = { 'clj' } }, { cmd = { 'lein', 'repl' } }, { cmd = { 'clojure' } } },
  scheme = { { cmd = { 'guile' } }, { cmd = { 'csi' } }, { cmd = { 'scheme' } } },
  racket = { { cmd = { 'racket' } } },
  lisp = { { cmd = { 'sbcl' } }, { cmd = { 'clisp' } } },
  hy = { { cmd = { 'hy' } } },
  janet = { { cmd = { 'janet' } } },
  fennel = { { cmd = { 'fennel' } } },
  perl = { { cmd = { 'perl', '-de', '1' } } },
  php = { { cmd = { 'psysh' } }, { cmd = { 'php', '-a' } } },
  swift = { { cmd = { 'swift', 'repl' } } },
  prolog = { { cmd = { 'swipl' } }, { cmd = { 'gprolog' } } },
  forth = { { cmd = { 'gforth' } } },
  tcl = { { cmd = { 'tclsh' } } },
  octave = { { cmd = { 'octave-cli', '--quiet' } }, { cmd = { 'octave', '--quiet' } } },
  sql = { { cmd = { 'sqlite3' } }, { cmd = { 'psql' } }, { cmd = { 'mysql' } } },
  maxima = { { cmd = { 'maxima', '--very-quiet' } } },
  stata = { { cmd = { 'stata' } } },
  wolfram = { { cmd = { 'wolframscript' } } },
  nix = { { cmd = { 'nix', 'repl' } } },
  fortran = { { cmd = { 'lfortran' } } },
}

local repls = {} -- { [lang] = { lang, bufnr, job, spec, timer } }
local tracked_buffers = {} -- { [bufnr] = { [lang] = true } }
local registered_bufs = {} -- { [bufnr] = true }
local kernelspecs_cache = nil

function M.normalize_language(lang)
  if not lang or lang == '' then
    return nil
  end
  lang = lang:lower()
  if LANGUAGE_ALIASES[lang] then
    return LANGUAGE_ALIASES[lang]
  end
  if lang:match('^ipython%d*$') or lang:match('^python%d*$') or lang:match('^py%d+$') then
    return 'python'
  end
  return lang
end

function M.reset_kernelspec_cache()
  kernelspecs_cache = nil
end

local function get_kernel_info(bufnr, metadata)
  if metadata and metadata.kernelspec then
    return metadata.kernelspec.language, metadata.kernelspec.name
  end
  local ok, yamldata = pcall(require('jupytext').get_yamldata, bufnr)
  if ok and yamldata then
    if yamldata.jupyter and yamldata.jupyter.kernelspec then
      return yamldata.jupyter.kernelspec.language, yamldata.jupyter.kernelspec.name
    elseif yamldata.kernelspec then
      return yamldata.kernelspec.language, yamldata.kernelspec.name
    end
  end
  return nil, nil
end

local function get_kernel_language(bufnr, metadata)
  local lang = get_kernel_info(bufnr, metadata)
  return M.normalize_language(lang)
end

local function parse_fence_language(info, bufnr, metadata)
  local trimmed = vim.trim(info or '')
  local lang = nil

  -- MyST directive: ```{code-cell} ipython3
  local directive, rest = trimmed:match('^{%s*([%w_%-]+)%s*}%s*(.*)$')
  if directive then
    if directive == 'code-cell' then
      lang = rest:match('^([%w_%-+#]+)')
    else
      lang = directive
    end
  else
    -- Quarto / RMarkdown chunk header: ```{python, echo=FALSE}
    local chunk_lang = trimmed:match('^{%s*([%w_%-+#]+)')
    if chunk_lang then
      lang = chunk_lang
    else
      -- Standard Markdown fenced block: ```python
      lang = trimmed:match('^([%w_%-+#]+)')
    end
  end

  return M.normalize_language(lang) or get_kernel_language(bufnr, metadata)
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

  local lang = get_kernel_language(bufnr, metadata) or M.normalize_language(vim.bo[bufnr].filetype)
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

local function normalize_spec(entry)
  if type(entry) ~= 'table' then
    return nil
  end
  if entry.cmd and type(entry.cmd) == 'table' then
    return entry
  end
  if type(entry[1]) == 'string' then
    return { cmd = entry }
  end
  return nil
end

local function pick_candidate(value, lang, bufnr, metadata)
  if type(value) == 'function' then
    value = value(lang, bufnr, metadata)
  end
  local single = normalize_spec(value)
  if single then
    if single.cmd[1] and vim.fn.executable(single.cmd[1]) == 1 then
      return single
    end
    return nil
  end
  if type(value) == 'table' then
    for _, item in ipairs(value) do
      local spec = normalize_spec(item)
      if spec and spec.cmd[1] and vim.fn.executable(spec.cmd[1]) == 1 then
        return spec
      end
    end
  end
  return nil
end

local function get_kernelspecs()
  if kernelspecs_cache ~= nil then
    return kernelspecs_cache
  end
  if vim.fn.executable('jupyter') ~= 1 then
    kernelspecs_cache = {}
    return kernelspecs_cache
  end
  local ok, proc = pcall(function()
    return vim.system({ 'jupyter', 'kernelspec', 'list', '--json' }, { text = true }):wait()
  end)
  if not ok or proc.code ~= 0 or not proc.stdout then
    kernelspecs_cache = {}
    return kernelspecs_cache
  end
  local dec_ok, decoded = pcall(vim.json.decode, proc.stdout)
  if dec_ok and type(decoded) == 'table' and type(decoded.kernelspecs) == 'table' then
    kernelspecs_cache = decoded.kernelspecs
  else
    kernelspecs_cache = {}
  end
  return kernelspecs_cache
end

local function resolve_jupyter_console(lang, bufnr, metadata)
  if vim.fn.executable('jupyter-console') ~= 1 then
    return nil
  end
  local kernel_lang, kernel_name = get_kernel_info(bufnr, metadata)
  if kernel_name and M.normalize_language(kernel_lang) == lang then
    return { cmd = { 'jupyter-console', '--kernel', kernel_name }, send_mode = 'bracketed' }
  end
  for name, info in pairs(get_kernelspecs()) do
    local spec_lang = info and info.spec and info.spec.language
    if M.normalize_language(spec_lang) == lang or M.normalize_language(name) == lang then
      return { cmd = { 'jupyter-console', '--kernel', name }, send_mode = 'bracketed' }
    end
  end
  return nil
end

function M.resolve_repl_spec(lang, bufnr, metadata)
  local raw_lang = type(lang) == 'string' and lang:lower() or nil
  lang = M.normalize_language(lang)
  if not lang then
    return nil
  end

  local ok_jp, jp = pcall(require, 'jupytext')
  local user_cmds = ok_jp and jp.get_option('repl_commands', bufnr) or {}
  if type(user_cmds) == 'table' then
    local user_entry = user_cmds[raw_lang]
    if user_entry == nil then
      user_entry = user_cmds[lang]
    end
    if user_entry == nil then
      for key, value in pairs(user_cmds) do
        if M.normalize_language(key) == lang then
          user_entry = value
          break
        end
      end
    end
    if user_entry == false then
      return nil
    elseif user_entry ~= nil then
      local spec = pick_candidate(user_entry, lang, bufnr, metadata)
      if spec then
        return spec
      end
    end
  end

  if DEFAULT_REPL_COMMANDS[lang] then
    local spec = pick_candidate(DEFAULT_REPL_COMMANDS[lang], lang, bufnr, metadata)
    if spec then
      return spec
    end
  end

  return resolve_jupyter_console(lang, bufnr, metadata)
end

function M.available_languages()
  local available = {}
  for lang, candidates in pairs(DEFAULT_REPL_COMMANDS) do
    local spec = pick_candidate(candidates, lang, 0, nil)
    if spec then
      available[lang] = spec.cmd[1]
    end
  end
  return available
end

function M.format_payload(lines, spec)
  local mode = spec and spec.send_mode or 'plain'
  local payload

  if mode == 'bracketed' then
    local open_code = '\27[200~'
    local close_code = '\27[201~'
    if #lines == 1 then
      payload = { open_code .. lines[1] .. close_code .. '\r' }
    else
      payload = { open_code .. lines[1] }
      for i = 2, #lines - 1 do
        table.insert(payload, lines[i])
      end
      table.insert(payload, lines[#lines] .. close_code)
      table.insert(payload, '\r')
    end
  elseif mode == 'python_normalized' then
    payload = M.normalize_python_lines(lines)
    if #payload > 0 then
      payload[#payload] = payload[#payload] .. '\r'
    end
  else
    payload = vim.deepcopy(lines)
    if #payload > 0 then
      payload[#payload] = payload[#payload] .. '\r'
    end
  end

  return payload
end

local function is_repl_alive(meta)
  if not meta or type(meta.bufnr) ~= 'number' or not vim.api.nvim_buf_is_valid(meta.bufnr) then
    return false
  end
  if type(meta.job) ~= 'number' or meta.job <= 0 then
    return false
  end
  return vim.fn.jobwait({ meta.job }, 0)[1] == -1
end

local function stop_timer(meta)
  if meta and meta.timer then
    pcall(meta.timer.stop, meta.timer)
    pcall(meta.timer.close, meta.timer)
    meta.timer = nil
  end
end

local function close_repl_meta(meta)
  if type(meta) ~= 'table' then
    return
  end
  stop_timer(meta)
  if meta.lang and repls[meta.lang] == meta then
    repls[meta.lang] = nil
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

local function open_repl_window(repl_buf, source_bufnr)
  local prev_win = vim.api.nvim_get_current_win()
  local ok_jp, jp = pcall(require, 'jupytext')
  local open_cmd = ok_jp and jp.get_option('repl_open_cmd', source_bufnr)
    or 'botright vsplit | vertical resize 70'
  local target_win = nil
  if type(open_cmd) == 'function' then
    target_win = open_cmd(repl_buf)
  else
    vim.cmd(open_cmd)
    target_win = vim.api.nvim_get_current_win()
  end
  if target_win and vim.api.nvim_win_is_valid(target_win) then
    vim.api.nvim_win_set_buf(target_win, repl_buf)
  end
  if vim.api.nvim_win_is_valid(prev_win) then
    vim.api.nvim_set_current_win(prev_win)
  end
  return target_win
end

local function start_terminal(cmd, opts)
  if vim.fn.has('nvim-0.11') == 1 then
    opts.term = true
    return vim.fn.jobstart(cmd, opts)
  end
  return vim.fn.termopen(cmd, opts)
end

local function scroll_repl_to_bottom(repl_buf)
  for _, win in ipairs(vim.fn.win_findbuf(repl_buf)) do
    if vim.api.nvim_win_is_valid(win) then
      vim.api.nvim_win_set_cursor(win, { vim.api.nvim_buf_line_count(repl_buf), 0 })
    end
  end
end

local function send_payload_now(meta, payload)
  if not is_repl_alive(meta) then
    return
  end
  if vim.fn.has('win32') == 1 then
    vim.fn.chansend(meta.job, table.concat(payload, '\r'))
  else
    vim.fn.chansend(meta.job, payload)
  end
  scroll_repl_to_bottom(meta.bufnr)
end

local function buffer_has_output(bufnr)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return false
  end
  for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    if line:match('%S') then
      return true
    end
  end
  return false
end

local function send_when_ready(meta, payload)
  local elapsed = 0
  local interval = 50
  local timeout = 1500
  local timer = vim.uv.new_timer()
  meta.timer = timer

  local function flush()
    stop_timer(meta)
    vim.schedule(function()
      send_payload_now(meta, payload)
    end)
  end

  timer:start(interval, interval, function()
    elapsed = elapsed + interval
    vim.schedule(function()
      if not is_repl_alive(meta) then
        stop_timer(meta)
        return
      end
      if buffer_has_output(meta.bufnr) or elapsed >= timeout then
        flush()
      end
    end)
  end)
end

local function get_or_create_repl(lang, source_bufnr, metadata)
  local existing = repls[lang]
  if is_repl_alive(existing) then
    if #vim.fn.win_findbuf(existing.bufnr) == 0 then
      open_repl_window(existing.bufnr, source_bufnr)
    end
    return existing, false
  end

  local spec = M.resolve_repl_spec(lang, source_bufnr, metadata)
  if not spec then
    return nil, false,
      string.format(
        'No REPL executable found for "%s". Install a REPL or jupyter-console, or set opts.repl_commands.%s.',
        lang,
        lang
      )
  end

  local prev_win = vim.api.nvim_get_current_win()
  local repl_buf = vim.api.nvim_create_buf(false, true)
  local meta = {
    lang = lang,
    bufnr = repl_buf,
    job = nil,
    spec = spec,
    timer = nil,
  }

  local target_win = open_repl_window(repl_buf, source_bufnr)
  local job_opts = {
    on_exit = function()
      vim.schedule(function()
        close_repl_meta(meta)
      end)
    end,
  }
  if spec.env then
    job_opts.env = spec.env
  end

  local job = nil
  if target_win and vim.api.nvim_win_is_valid(target_win) then
    job = vim.api.nvim_win_call(target_win, function()
      return start_terminal(spec.cmd, job_opts)
    end)
  else
    job = start_terminal(spec.cmd, job_opts)
  end
  if vim.api.nvim_win_is_valid(prev_win) then
    vim.api.nvim_set_current_win(prev_win)
  end
  if not job or job <= 0 then
    if vim.api.nvim_buf_is_valid(repl_buf) then
      pcall(vim.api.nvim_buf_delete, repl_buf, { force = true })
    end
    return nil, false, 'Failed to start REPL: ' .. table.concat(spec.cmd, ' ')
  end

  meta.job = job
  vim.bo[repl_buf].filetype = 'jupytext_repl'
  repls[lang] = meta
  return meta, true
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
  for lang in pairs(langs) do
    local meta = repls[lang]
    if type(meta) == 'table' and type(meta.bufnr) == 'number' then
      repl_bufs[meta.bufnr] = meta
    end
  end
  return repl_bufs
end

function M.close(bufnr, lang)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local closed = false

  if lang then
    local normalized = M.normalize_language(lang)
    if normalized and repls[normalized] then
      close_repl_meta(repls[normalized])
      closed = true
    end
    if tracked_buffers[bufnr] then
      tracked_buffers[bufnr][normalized] = nil
    end
    return closed
  end

  local langs = tracked_buffers[bufnr]
  tracked_buffers[bufnr] = nil
  registered_bufs[bufnr] = nil
  pcall(vim.api.nvim_del_augroup_by_name, 'JupytextReplClose' .. bufnr)
  if not langs then
    return false
  end
  for tracked_lang in pairs(langs) do
    if repls[tracked_lang] then
      close_repl_meta(repls[tracked_lang])
      closed = true
    end
  end
  return closed
end

function M.close_all()
  local closed = false
  local to_close = {}
  for _, meta in pairs(repls) do
    table.insert(to_close, meta)
  end
  for bufnr in pairs(registered_bufs) do
    pcall(vim.api.nvim_del_augroup_by_name, 'JupytextReplClose' .. bufnr)
  end
  tracked_buffers = {}
  registered_bufs = {}
  for _, meta in ipairs(to_close) do
    close_repl_meta(meta)
    closed = true
  end
  return closed
end

local function should_auto_close(bufnr)
  local ok_jp, jp = pcall(require, 'jupytext')
  if not ok_jp then
    return true
  end
  return jp.get_option('repl_auto_close', bufnr) ~= false
end

function M.cleanup_buffer(bufnr)
  local auto_close = should_auto_close(bufnr)
  local langs = tracked_buffers[bufnr]
  tracked_buffers[bufnr] = nil
  registered_bufs[bufnr] = nil
  pcall(vim.api.nvim_del_augroup_by_name, 'JupytextReplClose' .. bufnr)
  if not langs or not auto_close then
    return
  end
  for lang in pairs(langs) do
    if not is_lang_still_in_use(lang, bufnr) and repls[lang] then
      close_repl_meta(repls[lang])
    end
  end
end

local function on_quit_pre(bufnr)
  if not should_auto_close(bufnr) then
    return
  end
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
  tracked_buffers[bufnr] = tracked_buffers[bufnr] or {}
  tracked_buffers[bufnr][lang] = true

  if not should_auto_close(bufnr) then
    return
  end
  if registered_bufs[bufnr] then
    return
  end
  registered_bufs[bufnr] = true
  local augroup = vim.api.nvim_create_augroup('JupytextReplClose' .. bufnr, { clear = true })
  vim.api.nvim_create_autocmd('QuitPre', {
    group = augroup,
    buffer = bufnr,
    desc = 'Close tracked REPL when quitting the last notebook window',
    callback = function()
      on_quit_pre(bufnr)
    end,
  })
  vim.api.nvim_create_autocmd({ 'BufDelete', 'BufWipeout' }, {
    group = augroup,
    buffer = bufnr,
    desc = 'Close tracked REPL when closing the notebook buffer',
    callback = function()
      M.cleanup_buffer(bufnr)
    end,
  })
end

function M.send_block(bufnr, metadata)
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

  local meta, newly_started, start_err = get_or_create_repl(block.lang, bufnr, metadata)
  if not meta then
    vim.notify(start_err or ('Failed to start REPL for ' .. block.lang), vim.log.levels.ERROR)
    return false
  end

  track_buffer(bufnr, block.lang)
  local payload = M.format_payload(block.lines, meta.spec)
  if newly_started then
    send_when_ready(meta, payload)
  else
    send_payload_now(meta, payload)
  end

  return true
end

return M
