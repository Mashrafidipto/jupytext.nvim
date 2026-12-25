local util = require('tests.test_util')
local iron_mod = require('jupytext.iron')

describe('iron.nvim code block extraction and sending', function()
  local orig_iron = package.loaded['iron.core']
  local orig_iron_cfg = package.loaded['iron.config']
  local orig_preload = package.preload['iron.core']
  local orig_cfg_preload = package.preload['iron.config']
  local orig_notify = vim.notify
  local notifications = {}

  before_each(function()
    notifications = {}
    vim.notify = function(msg, level)
      table.insert(notifications, { msg = msg, level = level })
    end
  end)

  after_each(function()
    package.loaded['iron.core'] = orig_iron
    package.loaded['iron.config'] = orig_iron_cfg
    package.preload['iron.core'] = orig_preload
    package.preload['iron.config'] = orig_cfg_preload
    vim.notify = orig_notify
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
    local py = iron_mod.extract_fenced_block(lines, 4, 0, nil)
    assert.are.same(py.lang, 'python')
    assert.are.same(py.lines, { 'x = 1', 'print(x)' })

    local jl = iron_mod.extract_fenced_block(lines, 11, 0, nil)
    assert.are.same(jl.lang, 'julia')
    assert.are.same(jl.lines, { 'println("hi")' })

    local between, err = iron_mod.extract_fenced_block(lines, 8, 0, nil)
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
    local b1 = iron_mod.extract_fenced_block(myst_lines, 2, 0, meta)
    assert.are.same(b1.lang, 'python')
    assert.are.same(b1.lines, { 'a = 2' })

    local b2 = iron_mod.extract_fenced_block(myst_lines, 5, 0, meta)
    assert.are.same(b2.lang, 'python')
    assert.are.same(b2.lines, { 'b = 3' })

    local b3 = iron_mod.extract_fenced_block(myst_lines, 8, 0, meta)
    assert.are.same(b3.lang, 'python')
    assert.are.same(b3.lines, { 'c = 4' })

    local b4 = iron_mod.extract_fenced_block(myst_lines, 11, 0, meta)
    assert.are.same(b4.lang, 'r')
    assert.are.same(b4.lines, { 'd <- 5' })

    local b5 = iron_mod.extract_fenced_block(myst_lines, 14, 0, meta)
    assert.are.same(b5.lang, 'python')
    assert.are.same(b5.lines, { 'if True:', '  print(1)' })
  end)

  it('returns an error for unclosed fenced blocks', function()
    local lines = { '```python', 'x = 1' }
    local block, err = iron_mod.extract_fenced_block(lines, 2, 0, nil)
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
    local md, md_err = iron_mod.extract_percent_block(lines, 2, 0, meta)
    assert.is_nil(md)
    assert.is_truthy(md_err)

    local code = iron_mod.extract_percent_block(lines, 5, 0, meta)
    assert.are.same(code.lang, 'julia')
    assert.are.same(code.lines, { 'x = 1', 'x + 1', '' })
  end)

  it('notifies cleanly when iron.nvim is not installed', function()
    package.loaded['iron.core'] = nil
    package.preload['iron.core'] = function()
      error('module iron.core not found')
    end
    local ok = iron_mod.send_block(0, nil)
    assert.is_false(ok)
    assert.is_true(#notifications == 1)
    assert.are.same(notifications[1].level, vim.log.levels.ERROR)
    assert.is_truthy(notifications[1].msg:find('iron%.nvim'))
  end)

  it('sends the extracted block to iron.core.send', function()
    local sent = nil
    package.loaded['iron.core'] = {
      send = function(ft, data)
        sent = { ft = ft, data = data }
      end,
    }
    local notebooks = util.notebooks()
    local ipynb_file = notebooks .. 'unpaired.ipynb'
    require('jupytext').setup({
      format = 'markdown',
      async_write = false,
      iron_send_block = '<leader>rb',
    })
    vim.cmd('edit ' .. ipynb_file)
    local buf_lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    local target_row = nil
    for i, line in ipairs(buf_lines) do
      if line:find('print%("Hello World"%)') then
        target_row = i
        break
      end
    end
    assert.is_truthy(target_row)
    vim.api.nvim_win_set_cursor(0, { target_row, 0 })
    assert.is_true(iron_mod.send_block(0, nil))
    assert.are.same(sent.ft, 'python')
    assert.are.same(sent.data, { 'print("Hello World")' })
    vim.cmd('bwipe!')
    vim.fn.delete(notebooks, 'rf')
  end)

  it('skips empty code blocks without calling iron.core.send', function()
    local called = false
    package.loaded['iron.core'] = {
      send = function()
        called = true
      end,
    }
    local bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = bufnr })
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { '```python', '   ', '```' })
    vim.api.nvim_set_current_buf(bufnr)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })
    assert.is_false(iron_mod.send_block(bufnr, nil))
    assert.is_false(called)
    assert.are.same(notifications[1].level, vim.log.levels.WARN)
    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)

  it('maps and disables iron_send_block cleanly via setup()', function()
    local j = require('jupytext')
    local notebooks = util.notebooks()
    local ipynb_file = notebooks .. 'unpaired.ipynb'
    local leader = vim.g.mapleader or '\\'

    j.setup({ format = 'markdown', iron_send_block = '<leader>cb' })
    vim.cmd('edit ' .. ipynb_file)
    local maps = vim.api.nvim_buf_get_keymap(0, 'n')
    local found = false
    for _, m in ipairs(maps) do
      if m.lhs == leader .. 'cb' and m.desc == 'Send code block to iron.nvim REPL' then
        found = true
      end
    end
    assert.is_true(found)
    vim.cmd('bwipe!')

    j.setup({ format = 'markdown', iron_send_block = false })
    assert.are.same(#notifications, 0)
    vim.cmd('edit ' .. ipynb_file)
    local maps_disabled = vim.api.nvim_buf_get_keymap(0, 'n')
    local still_found = false
    for _, m in ipairs(maps_disabled) do
      if m.desc == 'Send code block to iron.nvim REPL' then
        still_found = true
      end
    end
    assert.is_false(still_found)
    vim.cmd('bwipe!')

    -- Re-enabling after false must not notify an invalid option error
    j.setup({ format = 'markdown', iron_send_block = '<leader>rb' })
    assert.are.same(#notifications, 0)
    j.setup()
    assert.are.same(#notifications, 0)
    vim.fn.delete(notebooks, 'rf')
  end)

  it('normalizes Python multi-line blocks for REPLs without a formatter', function()
    local queue_lines = {
      'class Queue(object):',
      '    ',
      '    def __init__(self):',
      '        self.data = []',
      '    ',
      '    def enqueue(self, item):',
      '        self.data.insert(0, item)',
    }
    assert.are.same(iron_mod.normalize_python_lines(queue_lines), {
      'class Queue(object):',
      '    def __init__(self):',
      '        self.data = []',
      '    def enqueue(self, item):',
      '        self.data.insert(0, item)',
      '',
    })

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
    assert.are.same(iron_mod.normalize_python_lines(mixed_lines), {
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

    local sent = nil
    package.loaded['iron.core'] = {
      send = function(ft, data)
        sent = { ft = ft, data = data }
      end,
    }
    local bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = bufnr })
    local buf_lines = { '```python' }
    vim.list_extend(buf_lines, queue_lines)
    table.insert(buf_lines, '```')
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, buf_lines)
    vim.api.nvim_set_current_buf(bufnr)
    vim.api.nvim_win_set_cursor(0, { 2, 0 })

    -- Without format in iron.config, lines are normalized
    package.loaded['iron.config'] = { repl_definition = { python = { command = { 'ipython' } } } }
    assert.is_true(iron_mod.send_block(bufnr, nil))
    assert.are.same(sent.data[#sent.data], '')
    assert.are.same(#sent.data, 6)

    -- With format already configured in iron.config, lines are left untouched
    package.loaded['iron.config'] = {
      repl_definition = { python = { command = { 'ipython' }, format = function(l) return l end } },
    }
    assert.is_true(iron_mod.send_block(bufnr, nil))
    assert.are.same(sent.data, queue_lines)
    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)
end)
