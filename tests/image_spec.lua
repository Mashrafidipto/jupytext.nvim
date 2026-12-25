local image = require('jupytext.image')

-- Valid 4x2 RGB PNG (base64-encoded)
local PNG_4X2_B64 =
  'iVBORw0KGgoAAAANSUhEUgAAAAQAAAACCAIAAADwyuo0AAAAEElEQVR4nGP4z8AARwzIHABvqgf5gNwAKAAAAABJRU5ErkJggg=='

describe('jupytext.image', function()
  local orig_img = vim.ui.img

  after_each(function()
    vim.ui.img = orig_img
    image.reset_support_cache()
  end)

  it('decodes base64 PNG strings and arrays and parses dimensions', function()
    local bytes = image.decode_png_base64(PNG_4X2_B64)
    assert.is_not_nil(bytes)
    local w, h = image.parse_png_dimensions(bytes)
    assert.are.same(w, 4)
    assert.are.same(h, 2)

    local mid = math.floor(#PNG_4X2_B64 / 2)
    local from_lines = image.decode_png_base64({
      PNG_4X2_B64:sub(1, mid) .. '\n',
      PNG_4X2_B64:sub(mid + 1),
    })
    assert.are.same(from_lines, bytes)

    assert.is_nil(image.decode_png_base64('not-a-png'))
    local bad_w, bad_h = image.parse_png_dimensions('short')
    assert.is_nil(bad_w)
    assert.is_nil(bad_h)
  end)

  it('computes scaled cell dimensions respecting max_width and max_height', function()
    local w1, h1 = image.compute_cell_size(800, 400, 80, 20)
    assert.are.same(w1, 80)
    assert.are.same(h1, 20)

    local w2, h2 = image.compute_cell_size(400, 800, 80, 20)
    assert.are.same(h2, 20)
    assert.are.same(w2, 20)
  end)

  it('extracts code cell PNG outputs and markdown attachments from notebook JSON', function()
    local json_lines = {
      vim.json.encode({
        cells = {
          {
            cell_type = 'markdown',
            source = { '![fig](attachment:chart.png)' },
            attachments = {
              ['chart.png'] = {
                ['image/png'] = PNG_4X2_B64,
              },
            },
          },
          {
            cell_type = 'code',
            source = { 'plot()' },
            outputs = {
              {
                output_type = 'display_data',
                data = { ['image/png'] = PNG_4X2_B64 },
              },
            },
          },
          {
            cell_type = 'code',
            source = { '1 + 1' },
            outputs = {},
          },
        },
      }),
    }

    local outputs, attachments = image.extract_notebook_images(json_lines)
    assert.are.same(#outputs, 2)
    assert.are.same(#outputs[1], 1)
    assert.are.same(#outputs[2], 0)
    assert.are.same(outputs[1][1].px_w, 4)
    assert.is_not_nil(attachments['chart.png'])
    assert.are.same(attachments['chart.png'].px_h, 2)
  end)

  it('anchors outputs, attachments, and local PNG links in markdown and skips code strings', function()
    local tempdir = vim.fn.tempname()
    vim.fn.mkdir(tempdir, 'p')
    local png_path = tempdir .. '/local.png'
    local png_bytes = image.decode_png_base64(PNG_4X2_B64)
    vim.fn.writefile(png_bytes, png_path)

    local lines = {
      '![att](attachment:chart.png)',
      '![loc](local.png)',
      '```python',
      'print("![ignored](local.png)")',
      '```',
      '```python',
      '1 + 1',
      '```',
    }
    local outputs = {
      { { bytes = png_bytes, px_w = 4, px_h = 2 } },
      {},
    }
    local attachments = {
      ['chart.png'] = { bytes = png_bytes, px_w = 4, px_h = 2 },
    }

    local groups = image.find_image_groups(lines, 'markdown', outputs, attachments, tempdir)
    assert.are.same(#groups, 3)
    assert.are.same(groups[1].anchor_row, 1)
    assert.are.same(groups[2].anchor_row, 2)
    assert.are.same(groups[3].anchor_row, 5)
    vim.fn.delete(tempdir, 'rf')
  end)

  it('anchors outputs in percent-format buffers and skips markdown cells', function()
    local png_bytes = image.decode_png_base64(PNG_4X2_B64)
    local lines = {
      '# %% [markdown]',
      '# Heading',
      '',
      '# %%',
      'plot()',
      '',
      '# %%',
      'x = 1',
    }
    local outputs = {
      { { bytes = png_bytes, px_w = 4, px_h = 2 } },
      {},
    }
    local groups = image.find_image_groups(lines, 'python', outputs, {}, nil)
    assert.are.same(#groups, 1)
    assert.are.same(groups[1].anchor_row, 5)
  end)

  it('attaches, renders via vim.ui.img, updates, and clears cleanly', function()
    local calls = { set = {}, del = {} }
    local next_id = 100
    rawset(vim.ui, 'img', {
      set = function(data_or_id, opts)
        table.insert(calls.set, { data_or_id = data_or_id, opts = opts })
        if type(data_or_id) == 'string' then
          next_id = next_id + 1
          return next_id
        end
        return data_or_id
      end,
      get = function()
        return nil
      end,
      del = function(id)
        table.insert(calls.del, id)
        return true
      end,
      _supported = function()
        return true
      end,
    })
    image.reset_support_cache()

    local orig_list_uis = vim.api.nvim_list_uis
    vim.api.nvim_list_uis = function()
      return { { stdout_tty = true } }
    end

    local bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = bufnr })
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
      '```python',
      'plot()',
      '```',
    })
    vim.api.nvim_set_current_buf(bufnr)
    local json_lines = {
      vim.json.encode({
        cells = {
          {
            cell_type = 'code',
            source = { 'plot()' },
            outputs = {
              {
                output_type = 'display_data',
                data = { ['image/png'] = PNG_4X2_B64 },
              },
            },
          },
        },
      }),
    }

    require('jupytext').setup({ image_max_height = 10 })
    assert.is_true(image.attach(bufnr, nil, json_lines, nil))
    image.render(bufnr)
    assert.is_true(#calls.set >= 1)
    assert.is_true(type(calls.set[1].data_or_id) == 'string')
    assert.are.same(calls.set[1].opts.row, 4)
    assert.are.same(calls.set[1].opts.zindex, -1)

    local ns = vim.api.nvim_get_namespaces()['jupytext_images']
    local marks = vim.api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, { details = true })
    assert.are.same(#marks, 1)
    assert.is_true(#marks[1][4].virt_lines > 0)

    -- Second render updates existing placement id instead of re-transmitting bytes
    image.render(bufnr)
    assert.is_true(#calls.set >= 2)
    assert.are.same(calls.set[2].data_or_id, 101)

    image.clear(bufnr)
    assert.are.same(calls.del, { 101 })
    local after_marks = vim.api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, {})
    assert.are.same(#after_marks, 0)

    vim.api.nvim_list_uis = orig_list_uis
    vim.api.nvim_buf_delete(bufnr, { force = true })
    require('jupytext').setup({ image_max_height = 20 })
  end)

  it('shows images only in normal mode and hides them in all other modes', function()
    local calls = { set = {}, del = {} }
    local next_id = 200
    rawset(vim.ui, 'img', {
      set = function(data_or_id, opts)
        table.insert(calls.set, { data_or_id = data_or_id, opts = opts })
        if type(data_or_id) == 'string' then
          next_id = next_id + 1
          return next_id
        end
        return data_or_id
      end,
      get = function()
        return nil
      end,
      del = function(id)
        table.insert(calls.del, id)
        return true
      end,
      _supported = function()
        return true
      end,
    })
    image.reset_support_cache()

    local orig_list_uis = vim.api.nvim_list_uis
    local orig_get_mode = vim.api.nvim_get_mode
    local cur_mode = 'n'
    vim.api.nvim_list_uis = function()
      return { { stdout_tty = true } }
    end
    vim.api.nvim_get_mode = function()
      return { mode = cur_mode, blocking = false }
    end

    local bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = bufnr })
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, {
      '```python',
      'plot()',
      '```',
    })
    vim.api.nvim_set_current_buf(bufnr)
    local json_lines = {
      vim.json.encode({
        cells = {
          {
            cell_type = 'code',
            source = { 'plot()' },
            outputs = {
              {
                output_type = 'display_data',
                data = { ['image/png'] = PNG_4X2_B64 },
              },
            },
          },
        },
      }),
    }

    require('jupytext').setup({ image_max_height = 10 })
    assert.is_true(image.attach(bufnr, nil, json_lines, nil))
    vim.wait(50, function()
      return #calls.set >= 1
    end, 10)
    assert.is_true(#calls.set >= 1)
    calls.set = {}
    calls.del = {}

    -- InsertEnter hides immediately even before nvim_get_mode() flips from 'n'
    vim.cmd.doautocmd({ args = { 'InsertEnter' }, mods = { emsg_silent = true } })
    assert.are.same(calls.del, { 201 })
    image.render(bufnr)
    assert.are.same(#calls.set, 0)

    -- Returning to normal mode restores image
    vim.cmd.doautocmd({ args = { 'InsertLeave' }, mods = { emsg_silent = true } })
    vim.wait(200, function()
      return #calls.set >= 1
    end, 20)
    assert.are.same(#calls.set, 1)
    assert.is_true(type(calls.set[1].data_or_id) == 'string')

    -- Non-normal modes (visual, visual-line, visual-block, replace, select, cmdline, operator-pending)
    for _, mode in ipairs({ 'v', 'V', '\22', 'R', 's', 'c', 'no', 't' }) do
      calls.set = {}
      calls.del = {}
      cur_mode = mode
      image.render(bufnr)
      assert.are.same(#calls.set, 0)
      assert.are.same(#calls.del, 1)
      cur_mode = 'n'
      vim.cmd.doautocmd({
        args = { 'ModeChanged', mode .. ':n' },
        mods = { emsg_silent = true },
      })
      -- Render for next iteration via direct call after restoring mode
      vim.wait(100, function()
        return #calls.set >= 1
      end, 10)
      if #calls.set == 0 then
        image.render(bufnr)
      end
      assert.are.same(#calls.set, 1)
    end

    vim.api.nvim_get_mode = orig_get_mode
    vim.api.nvim_list_uis = orig_list_uis
    vim.api.nvim_buf_delete(bufnr, { force = true })
    require('jupytext').setup({ image_max_height = 20 })
  end)

  it('refreshes images when a markdown image path changes without touching undo', function()
    local calls = { set = {}, del = {} }
    local next_id = 300
    rawset(vim.ui, 'img', {
      set = function(data_or_id, opts)
        table.insert(calls.set, { data_or_id = data_or_id, opts = opts })
        if type(data_or_id) == 'string' then
          next_id = next_id + 1
          return next_id
        end
        return data_or_id
      end,
      get = function()
        return nil
      end,
      del = function(id)
        table.insert(calls.del, id)
        return true
      end,
      _supported = function()
        return true
      end,
    })
    image.reset_support_cache()

    local orig_list_uis = vim.api.nvim_list_uis
    vim.api.nvim_list_uis = function()
      return { { stdout_tty = true } }
    end

    local tempdir = vim.fn.tempname()
    vim.fn.mkdir(tempdir, 'p')
    local png_a = tempdir .. '/a.png'
    local png_b = tempdir .. '/b.png'
    local bytes_a = image.decode_png_base64(PNG_4X2_B64)
    vim.fn.writefile(bytes_a, png_a)
    vim.fn.writefile(bytes_a, png_b)

    local bufnr = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_set_option_value('filetype', 'markdown', { buf = bufnr })
    vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { '![a](a.png)' })
    vim.api.nvim_set_current_buf(bufnr)

    require('jupytext').setup({ image_max_height = 5 })
    assert.is_true(image.attach(bufnr, tempdir .. '/nb.ipynb', {}, nil))
    vim.wait(50, function()
      return #calls.set >= 1
    end, 10)
    calls.set = {}
    calls.del = {}

    -- Change path and refresh; old placement is deleted and new image is sent
    vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, { '![b](b.png)' })
    assert.is_true(image.refresh(bufnr))
    assert.are.same(calls.del, { 301 })
    assert.is_true(#calls.set >= 1)
    assert.is_true(type(calls.set[1].data_or_id) == 'string')

    -- Removing the image link clears placements on refresh
    calls.set = {}
    calls.del = {}
    vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, { 'plain text' })
    assert.is_false(image.refresh(bufnr))
    assert.are.same(calls.del, { 302 })
    assert.are.same(#calls.set, 0)

    vim.api.nvim_list_uis = orig_list_uis
    vim.api.nvim_buf_delete(bufnr, { force = true })
    vim.fn.delete(tempdir, 'rf')
    require('jupytext').setup({ image_max_height = 20 })
  end)

  it('gracefully skips rendering when vim.ui.img is unavailable', function()
    -- vim.ui uses vim._defer_require, so rawset(..., false) prevents lazy reload
    rawset(vim.ui, 'img', false)
    image.reset_support_cache()
    assert.is_false(image.is_available())
    assert.is_false(image.is_supported())
    local bufnr = vim.api.nvim_create_buf(false, true)
    assert.is_false(image.attach(bufnr, nil, {}, nil))
    vim.api.nvim_buf_delete(bufnr, { force = true })
  end)
end)
