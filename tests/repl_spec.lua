local util = require('tests.test_util')
local repl = require('jupytext.repl')

describe('built-in terminal REPL', function()
  local orig_notify = vim.notify
  local orig_executable = vim.fn.executable
  local orig_jobstart = vim.fn.jobstart
  local orig_termopen = vim.fn.termopen
  local orig_jobwait = vim.fn.jobwait
  local orig_jobstop = vim.fn.jobstop
  local orig_chansend = vim.fn.chansend
  local notifications = {}

  before_each(function()
    notifications = {}
    vim.notify = function(msg, level)
      table.insert(notifications, { msg = msg, level = level })
    end
    repl.reset_kernelspec_cache()
  end)

  after_each(function()
    repl.close_all()
    vim.notify = orig_notify
    vim.fn.executable = orig_executable
    vim.fn.jobstart = orig_jobstart
    vim.fn.termopen = orig_termopen
    vim.fn.jobwait = orig_jobwait
    vim.fn.jobstop = orig_jobstop
    vim.fn.chansend = orig_chansend
    repl.reset_kernelspec_cache()
  end)

  it('extracts standard markdown fenced blocks without fence lines', function()
    local lines = {
      '# Title',
      '',
      '```python',
      'x = 1',
      'print(x)',
      '```',
      '',
      'Some prose between blocks',
      '',
      '```julia',
      'println("hi")',
      '```',
    }
    local py = repl.extract_fenced_block(lines, 4, 0, nil)
    assert.are.same(py.lang, 'python')
    assert.are.same(py.lines, { 'x = 1', 'print(x)' })

    local jl = repl.extract_fenced_block(lines, 11, 0, nil)
    assert.are.same(jl.lang, 'julia')
    assert.are.same(jl.lines, { 'println("hi")' })

    local between, err = repl.extract_fenced_block(lines, 8, 0, nil)
    assert.is_nil(between)
    assert.is_truthy(err)
  end)

  it('supports MyST, Quarto, tilde, multi-backtick, and indented fences', function()
    local myst_lines = {
      '```{code-cell} ipython3',
      'a = 2',
      '```',
      '```{code-cell}',
      'b = 3',
      '```',
      '```{python, echo=FALSE}',
      'c = 4',
      '```',
      '~~~~R',
      'd <- 5',
      '~~~~',
      '  ````python',
      '  if True:',
      '    print(1)',
      '  ````',
    }
    local meta = { kernelspec = { language = 'python' } }
    assert.are.same(repl.extract_fenced_block(myst_lines, 2, 0, meta).lang, 'python')
    assert.are.same(repl.extract_fenced_block(myst_lines, 5, 0, meta).lang, 'python')
    assert.are.same(repl.extract_fenced_block(myst_lines, 8, 0, meta).lang, 'python')
    assert.are.same(repl.extract_fenced_block(myst_lines, 11, 0, meta).lang, 'r')
    assert.are.same(
      repl.extract_fenced_block(myst_lines, 14, 0, meta).lines,
      { 'if True:', '  print(1)' }
    )
  end)

  it('normalizes shorthand aliases for Jupyter languages', function()
    local lines = {
      '```py',
      'x = 1',
      '```',
      '```py3',
      'y = 2',
      '```',
      '```jl',
      'z = 3',
      '```',
      '```bash',
      'echo hi',
      '```',
      '```js',
      'console.log(1)',
      '```',
      '```c++',
      'int a = 1;',
      '```',
      '```c#',
      'var a = 1;',
      '```',
      '```rs',
      'let x = 1;',
      '```',
    }
    assert.are.same(repl.extract_fenced_block(lines, 2, 0, nil).lang, 'python')
    assert.are.same(repl.extract_fenced_block(lines, 5, 0, nil).lang, 'python')
    assert.are.same(repl.extract_fenced_block(lines, 8, 0, nil).lang, 'julia')
    assert.are.same(repl.extract_fenced_block(lines, 11, 0, nil).lang, 'sh')
    assert.are.same(repl.extract_fenced_block(lines, 14, 0, nil).lang, 'javascript')
    assert.are.same(repl.extract_fenced_block(lines, 17, 0, nil).lang, 'cpp')
    assert.are.same(repl.extract_fenced_block(lines, 20, 0, nil).lang, 'csharp')
    assert.are.same(repl.extract_fenced_block(lines, 23, 0, nil).lang, 'rust')
  end)

  it('returns an error for unclosed fenced blocks', function()
    local lines = { '```python', 'x = 1' }
    local block, err = repl.extract_fenced_block(lines, 2, 0, nil)
    assert.is_nil(block)
    assert.are.same(err, 'Unclosed code block')
  end)

  it('extracts percent-style code cells and skips markdown cells', function()
    local lines = {
      '# %% [markdown]',
      '# Heading',
      '',
      '# %%',
      'x = 1',
      'x + 1',
      '',
      '# %%',
      'print(x)',
    }
    local meta = { kernelspec = { language = 'julia' } }
    local md, md_err = repl.extract_percent_block(lines, 2, 0, meta)
    assert.is_nil(md)
    assert.is_truthy(md_err)

    local code = repl.extract_percent_block(lines, 5, 0, meta)
    assert.are.same(code.lang, 'julia')
    assert.are.same(code.lines, { 'x = 1', 'x + 1', '' })
  end)

  it('formats payloads for bracketed, python_normalized, and plain modes', function()
    local bp = repl.format_payload({ 'a = 1', '', 'b = 2' }, { send_mode = 'bracketed' })
    assert.are.same(bp, { '\27[200~a = 1', '', 'b = 2\27[201~', '\r' })

    local bp1 = repl.format_payload({ 'print(1)' }, { send_mode = 'bracketed' })
    assert.are.same(bp1, { '\27[200~print(1)\27[201~\r' })

    local norm = repl.format_payload({
      'class Q:',
      '    ',
      '    def f(self):',
      '        return 1',
    }, { send_mode = 'python_normalized' })
    assert.are.same(norm, { 'class Q:', '    def f(self):', '        return 1', '\r' })

    local plain = repl.format_payload({ 'x = 1', 'x + 1' }, { send_mode = 'plain' })
    assert.are.same(plain, { 'x = 1', 'x + 1\r' })
  end)

  it('normalizes Python blocks while preserving triple-quoted strings and continuations', function()
    local mixed_lines = {
      'if True:',
      '    s = """a',
      '',
      'b"""',
      'else:',
      '    x = [',
      '        1,',
      '    ]',
      'print(x)',
    }
    assert.are.same(repl.normalize_python_lines(mixed_lines), {
      'if True:',
      '    s = """a',
      '',
      'b"""',
      'else:',
      '    x = [',
      '        1,',
      '    ]',
      '',
      'print(x)',
    })
  end)

  it('resolves built-in, custom repl_commands, and jupyter-console fallback', function()
    vim.fn.executable = function(bin)
      if bin == 'my-custom-repl' or bin == 'jupyter-console' or bin == 'evcxr' then
        return 1
      end
      return 0
    end
    require('jupytext').setup({
      repl_commands = {
        customlang = { 'my-custom-repl', '--flag' },
      },
    })

    local custom = repl.resolve_repl_spec('customlang', 0, nil)
    assert.are.same(custom.cmd, { 'my-custom-repl', '--flag' })

    local rust = repl.resolve_repl_spec('rs', 0, nil)
    assert.are.same(rust.cmd, { 'evcxr' })

    local fallback = repl.resolve_repl_spec('lean', 0, {
      kernelspec = { language = 'lean', name = 'lean4' },
    })
    assert.are.same(fallback.cmd, { 'jupyter-console', '--kernel', 'lean4' })
    assert.are.same(fallback.send_mode, 'bracketed')

    local missing = repl.resolve_repl_spec('nonexistent_lang', 0, nil)
    assert.is_nil(missing)
  end)

  it('accepts alias keys and false disables in repl_commands', function()
    vim.fn.executable = function(bin)
      if bin == 'my-py' or bin == 'ipython' or bin == 'jupyter-console' then
        return 1
      end
      return 0
    end
    require('jupytext').setup({
      repl_commands = {
        py = { 'my-py', '-i' },
        lean = false,
      },
    })
    assert.are.same(repl.resolve_repl_spec('python', 0, nil).cmd, { 'my-py', '-i' })
    assert.are.same(repl.resolve_repl_spec('py3', 0, nil).cmd, { 'my-py', '-i' })
    assert.is_nil(repl.resolve_repl_spec('lean', 0, {
      kernelspec = { language = 'lean', name = 'lean4' },
    }))
  end)

  it('supports g: and b: overrides for keybindings and dynamic repl_auto_close', function()
    local j = require('jupytext')
    local notebooks = util.notebooks()
    local ipynb_file = notebooks .. 'unpaired.ipynb'
    local leader = vim.g.mapleader or '\\'

    j.setup({ format = 'markdown', send_block = '<leader>jb', close_repl = '<leader>jq' })
    vim.g.jupytext_send_block = '<leader>gs'
    vim.g.jupytext_close_repl = '<leader>gx'
    vim.cmd('edit ' .. ipynb_file)
    local maps = vim.api.nvim_buf_get_keymap(0, 'n')
    local got_send, got_close = nil, nil
    for _, m in ipairs(maps) do
      if m.desc == 'Send code block to REPL terminal' then
        got_send = m.lhs
      elseif m.desc == 'Close REPL terminal' then
        got_close = m.lhs
      end
    end
    assert.are.same(got_send, leader .. 'gs')
    assert.are.same(got_close, leader .. 'gx')
    vim.cmd('bwipe!')

    vim.api.nvim_create_autocmd('BufReadPre', {
      pattern = '*.ipynb',
      once = true,
      callback = function(args)
        vim.b[args.buf].jupytext_send_block = '<leader>bs'
        vim.b[args.buf].jupytext_close_repl = false
      end,
    })
    vim.cmd('edit ' .. ipynb_file)
    local bmaps = vim.api.nvim_buf_get_keymap(0, 'n')
    local b_send, b_close = nil, nil
    for _, m in ipairs(bmaps) do
      if m.desc == 'Send code block to REPL terminal' then
        b_send = m.lhs
      elseif m.desc == 'Close REPL terminal' then
        b_close = m.lhs
      end
    end
    assert.are.same(b_send, leader .. 'bs')
    assert.is_nil(b_close)
    vim.cmd('bwipe!')
    vim.g.jupytext_send_block = nil
    vim.g.jupytext_close_repl = nil
    vim.fn.delete(notebooks, 'rf')

    -- Dynamic b:jupytext_repl_auto_close = false prevents close after REPL opened
    local stopped_jobs = {}
    vim.fn.executable = function(bin)
      return bin == 'ipython' and 1 or 0
    end
    local function fake_start()
      return 909
    end
    vim.fn.jobstart = fake_start
    vim.fn.termopen = fake_start
    vim.fn.jobwait = function()
      return { -1 }
    end
    vim.fn.jobstop = function(job)
      table.insert(stopped_jobs, job)
      return 1
    end
    vim.fn.chansend = function()
      return 1
    end

    j.setup({ repl_auto_close = true })
    local nb = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = nb })
    vim.api.nvim_buf_set_lines(nb, 0, -1, false, { '```py', 'x = 1', '```' })
    vim.api.nvim_set_current_buf(nb)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_true(repl.send_block(nb, nil))
    vim.b[nb].jupytext_repl_auto_close = false
    vim.api.nvim_buf_delete(nb, { force = true })
    assert.are.same(stopped_jobs, {})
    assert.is_true(repl.close_all())
    assert.are.same(stopped_jobs, { 909 })
  end)

  it('skips empty blocks and notifies when no REPL executable is found', function()
    local bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = bufnr })
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { '```python', '   ', '```' })
    vim.api.nvim_set_current_buf(bufnr)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_false(repl.send_block(bufnr, nil))
    assert.are.same(notifications[1].level, vim.log.levels.WARN)

    notifications = {}
    vim.fn.executable = function()
      return 0
    end
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { '```python', 'x = 1', '```' })
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_false(repl.send_block(bufnr, nil))
    assert.are.same(notifications[1].level, vim.log.levels.ERROR)
    assert.is_truthy(notifications[1].msg:find('No REPL executable found'))
    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)

  it('maps send_block, close_repl, and :JupytextCloseRepl cleanly via setup()', function()
    local j = require('jupytext')
    local notebooks = util.notebooks()
    local ipynb_file = notebooks .. 'unpaired.ipynb'
    local leader = vim.g.mapleader or '\\'

    j.setup({ format = 'markdown', send_block = '<leader>cb', close_repl = '<leader>cq' })
    vim.cmd('edit ' .. ipynb_file)
    local maps = vim.api.nvim_buf_get_keymap(0, 'n')
    local has_send, has_close = false, false
    for _, m in ipairs(maps) do
      if m.lhs == leader .. 'cb' and m.desc == 'Send code block to REPL terminal' then
        has_send = true
      elseif m.lhs == leader .. 'cq' and m.desc == 'Close REPL terminal' then
        has_close = true
      end
    end
    assert.is_true(has_send)
    assert.is_true(has_close)
    assert.are.same(vim.fn.exists(':JupytextCloseRepl'), 2)
    vim.cmd('bwipe!')

    j.setup({ format = 'markdown', send_block = false, close_repl = false })
    assert.are.same(#notifications, 0)
    vim.cmd('edit ' .. ipynb_file)
    local maps_disabled = vim.api.nvim_buf_get_keymap(0, 'n')
    local still_found = false
    for _, m in ipairs(maps_disabled) do
      if m.desc == 'Send code block to REPL terminal' or m.desc == 'Close REPL terminal' then
        still_found = true
      end
    end
    assert.is_false(still_found)
    vim.cmd('bwipe!')
    vim.fn.delete(notebooks, 'rf')
  end)

  it('opens, closes manually via close(), keeps shared REPL, and closes on QuitPre', function()
    local stopped_jobs = {}
    local next_job = 100
    vim.fn.executable = function(bin)
      return bin == 'ipython' and 1 or 0
    end
    local function fake_start(_, _)
      next_job = next_job + 1
      return next_job
    end
    vim.fn.jobstart = fake_start
    vim.fn.termopen = fake_start
    vim.fn.jobwait = function()
      return { -1 }
    end
    vim.fn.jobstop = function(job)
      table.insert(stopped_jobs, job)
      return 1
    end
    vim.fn.chansend = function()
      return 1
    end

    require('jupytext').setup({ repl_auto_close = false })
    local nb1 = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = nb1 })
    vim.api.nvim_buf_set_lines(nb1, 0, -1, false, { '```py', 'x = 1', '```' })
    vim.api.nvim_set_current_buf(nb1)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_true(repl.send_block(nb1, nil))
    assert.are.same(#vim.api.nvim_tabpage_list_wins(0), 2)

    -- Manual close works even when repl_auto_close = false
    assert.is_true(repl.close(nb1))
    assert.are.same(stopped_jobs, { 101 })
    assert.are.same(#vim.api.nvim_tabpage_list_wins(0), 1)

    -- With repl_auto_close = true, deleting nb1 keeps REPL alive while py_buf exists
    require('jupytext').setup({ repl_auto_close = true })
    local py_buf = vim.api.nvim_create_buf(true, true)
    vim.api.nvim_set_option_value('filetype', 'python', { buf = py_buf })
    assert.is_true(repl.send_block(nb1, nil))
    vim.api.nvim_buf_delete(nb1, { force = true })
    assert.are.same(stopped_jobs, { 101 })

    -- Closing nb2 with no other python buffers stops job 102
    vim.api.nvim_buf_delete(py_buf, { force = true })
    local nb2 = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = nb2 })
    vim.api.nvim_buf_set_lines(nb2, 0, -1, false, { '```py', 'y = 2', '```' })
    vim.api.nvim_set_current_buf(nb2)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_true(repl.send_block(nb2, nil))
    vim.api.nvim_buf_delete(nb2, { force = true })
    assert.are.same(stopped_jobs, { 101, 102 })

    -- QuitPre closes REPL split when only notebook and REPL remain
    local nb3 = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = nb3 })
    vim.api.nvim_buf_set_lines(nb3, 0, -1, false, { '```py', 'z = 3', '```' })
    vim.api.nvim_set_current_buf(nb3)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_true(repl.send_block(nb3, nil))
    assert.are.same(#vim.api.nvim_tabpage_list_wins(0), 2)
    vim.cmd.doautocmd({ args = { 'QuitPre' }, mods = { emsg_silent = true } })
    assert.are.same(stopped_jobs, { 101, 102, 103 })
    assert.are.same(#vim.api.nvim_tabpage_list_wins(0), 1)
    vim.api.nvim_buf_delete(nb3, { force = true })
  end)
end)
