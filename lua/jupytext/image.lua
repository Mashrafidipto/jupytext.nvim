local M = {}

local PNG_SIGNATURE = '\137PNG\r\n\026\n'
local MARKDOWN_FILETYPES = {
  markdown = true,
  quarto = true,
  rmd = true,
}

local ns = vim.api.nvim_create_namespace('jupytext_images')
local buffers = {}
local supported_cache = nil

function M.is_available()
  return vim.ui ~= nil and type(vim.ui.img) == 'table' and type(vim.ui.img.set) == 'function'
end

function M.is_supported()
  if not M.is_available() then
    return false
  end
  if supported_cache ~= nil then
    return supported_cache
  end
  if #vim.api.nvim_list_uis() == 0 then
    return false
  end
  if type(vim.ui.img._supported) ~= 'function' then
    supported_cache = true
    return true
  end
  local ok, supported = pcall(vim.ui.img._supported, { timeout = 500 })
  supported_cache = ok and supported == true
  return supported_cache
end

function M.reset_support_cache()
  supported_cache = nil
end

function M.parse_png_dimensions(bytes)
  if type(bytes) ~= 'string' or #bytes < 24 then
    return nil, nil
  end
  if bytes:sub(1, 8) ~= PNG_SIGNATURE then
    return nil, nil
  end
  if bytes:sub(13, 16) ~= 'IHDR' then
    return nil, nil
  end
  local w1, w2, w3, w4 = bytes:byte(17, 20)
  local h1, h2, h3, h4 = bytes:byte(21, 24)
  local width = w1 * 16777216 + w2 * 65536 + w3 * 256 + w4
  local height = h1 * 16777216 + h2 * 65536 + h3 * 256 + h4
  if width <= 0 or height <= 0 then
    return nil, nil
  end
  return width, height
end

function M.decode_png_base64(value)
  if type(value) == 'table' then
    value = table.concat(value, '')
  end
  if type(value) ~= 'string' or value == '' then
    return nil
  end
  local cleaned = value:gsub('%s+', '')
  local ok, decoded = pcall(vim.base64.decode, cleaned)
  if not ok or type(decoded) ~= 'string' then
    return nil
  end
  if decoded:sub(1, 8) ~= PNG_SIGNATURE then
    return nil
  end
  return decoded
end

function M.compute_cell_size(px_w, px_h, max_width, max_height)
  max_width = math.max(1, max_width or 80)
  max_height = math.max(1, max_height or 20)
  if not px_w or not px_h or px_w <= 0 or px_h <= 0 then
    return math.min(max_width, 40), math.min(max_height, 12)
  end
  -- Assume a typical ~1:2 terminal cell width-to-height ratio.
  local width = max_width
  local height = math.max(1, math.ceil((px_h / px_w) * width * 0.5))
  if height > max_height then
    height = max_height
    width = math.max(1, math.min(max_width, math.floor(height * 2 * (px_w / px_h))))
  end
  return width, height
end

function M.extract_notebook_images(json_lines)
  local json_str = table.concat(json_lines or {}, '\n')
  if json_str == '' then
    return {}, {}
  end
  local ok, data = pcall(vim.json.decode, json_str)
  if not ok or type(data) ~= 'table' or type(data.cells) ~= 'table' then
    return {}, {}
  end

  local code_outputs = {}
  local attachments = {}

  for _, cell in ipairs(data.cells) do
    if cell.cell_type == 'code' then
      local cell_imgs = {}
      if type(cell.outputs) == 'table' then
        for _, output in ipairs(cell.outputs) do
          if type(output.data) == 'table' and output.data['image/png'] then
            local bytes = M.decode_png_base64(output.data['image/png'])
            if bytes then
              local px_w, px_h = M.parse_png_dimensions(bytes)
              table.insert(cell_imgs, { bytes = bytes, px_w = px_w, px_h = px_h })
            end
          end
        end
      end
      table.insert(code_outputs, cell_imgs)
    elseif cell.cell_type == 'markdown' and type(cell.attachments) == 'table' then
      for name, mime_bundle in pairs(cell.attachments) do
        if type(mime_bundle) == 'table' and mime_bundle['image/png'] then
          local bytes = M.decode_png_base64(mime_bundle['image/png'])
          if bytes then
            local px_w, px_h = M.parse_png_dimensions(bytes)
            attachments[name] = { bytes = bytes, px_w = px_w, px_h = px_h }
          end
        end
      end
    end
  end

  return code_outputs, attachments
end

local function is_percent_marker(line)
  return line:match('^%s*#%s*%%%%')
    or line:match('^%s*//%s*%%%%')
    or line:match('^%s*%%%s*%%%%')
    or line:match('^%s*%-%-%s*%%%%')
end

local function parse_markdown_image_targets(line)
  local targets = {}
  for raw in line:gmatch('!%[.-%]%((.-)%)') do
    local target = vim.trim(raw)
    if target:sub(1, 1) == '<' then
      target = target:match('^<([^>]+)>') or target
    else
      target = target:match('^(%S+)') or target
    end
    if target ~= '' then
      table.insert(targets, target)
    end
  end
  return targets
end

local function read_local_png(target, base_dir)
  if target:match('^%a+://') then
    return nil
  end
  if not target:lower():match('%.png$') then
    return nil
  end
  local path = target
  if path:sub(1, 1) ~= '/' and base_dir and base_dir ~= '' then
    path = base_dir .. '/' .. target
  end
  local stat = vim.uv.fs_stat(path)
  if not stat or stat.type ~= 'file' then
    return nil
  end
  local ok, bytes = pcall(vim.fn.readblob, path)
  if not ok or type(bytes) ~= 'string' or bytes:sub(1, 8) ~= PNG_SIGNATURE then
    return nil
  end
  local px_w, px_h = M.parse_png_dimensions(bytes)
  return { bytes = bytes, px_w = px_w, px_h = px_h }
end

local function find_markdown_anchors(lines, code_outputs, attachments, base_dir)
  local groups = {}
  local open_idx = nil
  local fence_char = nil
  local fence_len = 0
  local code_cell_idx = 0

  for i, line in ipairs(lines) do
    if not open_idx then
      local _, fence, info = line:match('^(%s*)(```+)(.*)$')
      if not fence then
        _, fence, info = line:match('^(%s*)(~~~+)(.*)$')
      end
      if fence then
        local char = fence:sub(1, 1)
        if not (char == '`' and info:find('`', 1, true)) then
          open_idx = i
          fence_char = char
          fence_len = #fence
        end
      else
        local line_imgs = {}
        for _, target in ipairs(parse_markdown_image_targets(line)) do
          if target:sub(1, 11) == 'attachment:' then
            local name = target:sub(12)
            if attachments[name] then
              table.insert(line_imgs, attachments[name])
            end
          else
            local img = read_local_png(target, base_dir)
            if img then
              table.insert(line_imgs, img)
            end
          end
        end
        if #line_imgs > 0 then
          table.insert(groups, { anchor_row = i, images = line_imgs })
        end
      end
    else
      local closing = line:match('^%s*(' .. fence_char .. '+)%s*$')
      if closing and #closing >= fence_len then
        code_cell_idx = code_cell_idx + 1
        local imgs = code_outputs[code_cell_idx]
        if imgs and #imgs > 0 then
          table.insert(groups, { anchor_row = i, images = imgs })
        end
        open_idx = nil
      end
    end
  end

  return groups
end

local function find_percent_anchors(lines, code_outputs)
  local groups = {}
  local cell_start = nil
  local is_code = false
  local code_cell_idx = 0

  local function flush(end_row)
    if cell_start and is_code then
      code_cell_idx = code_cell_idx + 1
      local imgs = code_outputs[code_cell_idx]
      if imgs and #imgs > 0 then
        local anchor = end_row
        while anchor > cell_start and not lines[anchor]:match('%S') do
          anchor = anchor - 1
        end
        table.insert(groups, { anchor_row = anchor, images = imgs })
      end
    end
  end

  for i, line in ipairs(lines) do
    if is_percent_marker(line) then
      flush(i - 1)
      cell_start = i
      local lower = line:lower()
      is_code = not (lower:find('%[markdown%]') or lower:find('%[raw%]'))
    end
  end
  flush(#lines)

  return groups
end

function M.find_image_groups(lines, filetype, code_outputs, attachments, base_dir)
  if MARKDOWN_FILETYPES[filetype] then
    return find_markdown_anchors(lines, code_outputs, attachments, base_dir)
  end
  return find_percent_anchors(lines, code_outputs)
end

local function delete_group_placements(group)
  for _, img in ipairs(group.images) do
    if img.id then
      pcall(vim.ui.img.del, img.id)
      img.id = nil
    end
  end
end

function M.hide(bufnr)
  local state = buffers[bufnr]
  if not state then
    return
  end
  for _, group in ipairs(state.groups) do
    delete_group_placements(group)
  end
end

function M.clear(bufnr)
  local state = buffers[bufnr]
  if not state then
    return
  end
  M.hide(bufnr)
  if vim.api.nvim_buf_is_valid(bufnr) then
    vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
  end
  pcall(vim.api.nvim_del_augroup_by_name, 'JupytextImages' .. bufnr)
  buffers[bufnr] = nil
end

local function is_normal_mode()
  return vim.api.nvim_get_mode().mode == 'n'
end

function M.render(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local state = buffers[bufnr]
  if not state or not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  if not M.is_available() then
    return
  end
  if not state.in_normal or (vim.api.nvim_get_current_buf() == bufnr and not is_normal_mode()) then
    M.hide(bufnr)
    return
  end

  local wins = vim.fn.win_findbuf(bufnr)
  if #wins == 0 then
    M.hide(bufnr)
    return
  end

  local winid = wins[1]
  local current_win = vim.api.nvim_get_current_win()
  for _, w in ipairs(wins) do
    if w == current_win then
      winid = w
      break
    end
  end

  local wininfo = vim.fn.getwininfo(winid)[1]
  if not wininfo then
    M.hide(bufnr)
    return
  end

  local win_top = wininfo.winrow
  local win_bottom = wininfo.winrow + wininfo.height - 1
  local text_col = wininfo.wincol + wininfo.textoff
  local max_width = math.max(1, wininfo.width - wininfo.textoff)
  local ok_jp, jp = pcall(require, 'jupytext')
  local configured_max_height = (ok_jp and jp.get_option('image_max_height', bufnr))
    or state.max_height
    or 20
  local max_height = math.max(1, math.min(configured_max_height, wininfo.height - 1))
  local line_count = vim.api.nvim_buf_line_count(bufnr)

  for _, group in ipairs(state.groups) do
    local pos = vim.api.nvim_buf_get_extmark_by_id(bufnr, ns, group.extmark_id, {})
    if not pos or #pos == 0 then
      delete_group_placements(group)
    else
      local anchor_row = math.min(line_count, pos[1] + 1)
      local line_text = vim.api.nvim_buf_get_lines(bufnr, anchor_row - 1, anchor_row, false)[1]
        or ''
      local end_col = math.max(1, #line_text)
      local spos = vim.fn.screenpos(winid, anchor_row, end_col)
      if not spos or spos.row == 0 then
        delete_group_placements(group)
      else
        local cursor_row = spos.row + 1
        local virt_lines = {}
        local specs = {}
        for _, img in ipairs(group.images) do
          local w, h = M.compute_cell_size(img.px_w, img.px_h, max_width, max_height)
          table.insert(specs, { img = img, row = cursor_row, col = text_col, width = w, height = h })
          for _ = 1, h do
            table.insert(virt_lines, { { '', 'Normal' } })
          end
          cursor_row = cursor_row + h
        end

        if #virt_lines ~= group.virt_height then
          group.extmark_id = vim.api.nvim_buf_set_extmark(bufnr, ns, anchor_row - 1, 0, {
            id = group.extmark_id,
            virt_lines = virt_lines,
            virt_lines_above = false,
          })
          group.virt_height = #virt_lines
        end

        for _, spec in ipairs(specs) do
          local img = spec.img
          local bottom_row = spec.row + spec.height - 1
          if spec.row >= win_top and bottom_row <= win_bottom then
            local opts = {
              row = spec.row,
              col = spec.col,
              width = spec.width,
              height = spec.height,
              zindex = -1,
            }
            if img.id then
              local ok = pcall(vim.ui.img.set, img.id, opts)
              if not ok then
                img.id = nil
              end
            end
            if not img.id then
              local ok, id = pcall(vim.ui.img.set, img.bytes, opts)
              if ok then
                img.id = id
              end
            end
          elseif img.id then
            pcall(vim.ui.img.del, img.id)
            img.id = nil
          end
        end
      end
    end
  end
end

local function read_notebook_json_lines(ipynb_file)
  if not ipynb_file or ipynb_file == '' or ipynb_file:find('^.+://') then
    return {}
  end
  local ok, lines = pcall(require('jupytext').read_file, ipynb_file, true)
  if ok and type(lines) == 'table' then
    return lines
  end
  return {}
end

local function create_group_extmarks(bufnr, groups, max_width, max_height)
  for _, group in ipairs(groups) do
    local virt_lines = {}
    for _, img in ipairs(group.images) do
      local _, h = M.compute_cell_size(img.px_w, img.px_h, max_width, max_height)
      for _ = 1, h do
        table.insert(virt_lines, { { '', 'Normal' } })
      end
    end
    group.virt_height = #virt_lines
    group.extmark_id = vim.api.nvim_buf_set_extmark(bufnr, ns, group.anchor_row - 1, 0, {
      virt_lines = virt_lines,
      virt_lines_above = false,
    })
  end
end

function M.refresh(bufnr, opts)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  if not M.is_available() or not vim.api.nvim_buf_is_valid(bufnr) then
    return false
  end
  local filetype = vim.bo[bufnr].filetype
  if filetype == 'json' then
    M.clear(bufnr)
    return false
  end

  local state = buffers[bufnr]
  if not state then
    local buf_name = vim.api.nvim_buf_get_name(bufnr)
    local json_lines = read_notebook_json_lines(buf_name)
    return M.attach(bufnr, buf_name, json_lines, nil)
  end

  if opts and opts.reload_file and state.ipynb_file and not state.ipynb_file:find('^.+://') then
    local json_lines = read_notebook_json_lines(state.ipynb_file)
    if #json_lines > 0 then
      state.code_outputs, state.attachments = M.extract_notebook_images(json_lines)
    end
  end

  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local groups =
    M.find_image_groups(lines, filetype, state.code_outputs, state.attachments, state.base_dir)
  M.hide(bufnr)
  vim.api.nvim_buf_clear_namespace(bufnr, ns, 0, -1)
  if #groups == 0 then
    state.groups = {}
    return false
  end
  if not M.is_supported() then
    state.groups = {}
    return false
  end

  local max_height = require('jupytext').get_option('image_max_height', bufnr) or 20
  local max_width = 80
  local wins = vim.fn.win_findbuf(bufnr)
  if #wins > 0 then
    local wininfo = vim.fn.getwininfo(wins[1])[1]
    if wininfo then
      max_width = math.max(1, wininfo.width - wininfo.textoff)
    end
  end
  create_group_extmarks(bufnr, groups, max_width, max_height)
  state.groups = groups
  state.max_height = max_height
  M.render(bufnr)
  return true
end

function M.attach(bufnr, ipynb_file, json_lines, _)
  M.clear(bufnr)
  if not M.is_available() then
    return false
  end
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return false
  end

  local code_outputs, attachments = M.extract_notebook_images(json_lines)
  local base_dir = nil
  if ipynb_file and not ipynb_file:find('^.+://') then
    base_dir = vim.fn.fnamemodify(ipynb_file, ':h')
  end
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local filetype = vim.bo[bufnr].filetype
  if filetype == 'json' then
    return false
  end
  local groups = M.find_image_groups(lines, filetype, code_outputs, attachments, base_dir)
  if #groups == 0 then
    return false
  end

  if not M.is_supported() then
    return false
  end

  local max_height = require('jupytext').get_option('image_max_height', bufnr) or 20
  local max_width = 80
  local wins = vim.fn.win_findbuf(bufnr)
  if #wins > 0 then
    local wininfo = vim.fn.getwininfo(wins[1])[1]
    if wininfo then
      max_width = math.max(1, wininfo.width - wininfo.textoff)
    end
  end

  create_group_extmarks(bufnr, groups, max_width, max_height)

  buffers[bufnr] = {
    groups = groups,
    max_height = max_height,
    ipynb_file = ipynb_file,
    code_outputs = code_outputs,
    attachments = attachments,
    base_dir = base_dir,
    in_normal = vim.api.nvim_get_current_buf() ~= bufnr or is_normal_mode(),
    render_pending = false,
  }

  local function schedule_render()
    local state = buffers[bufnr]
    if not state or state.render_pending then
      return
    end
    state.render_pending = true
    vim.schedule(function()
      local cur = buffers[bufnr]
      if cur then
        cur.render_pending = false
      end
      M.render(bufnr)
    end)
  end

  local augroup = vim.api.nvim_create_augroup('JupytextImages' .. bufnr, { clear = true })
  vim.api.nvim_create_autocmd({
    'WinScrolled',
    'WinResized',
    'VimResized',
    'BufWinEnter',
  }, {
    group = augroup,
    callback = function()
      M.render(bufnr)
    end,
  })
  vim.api.nvim_create_autocmd('TextChanged', {
    group = augroup,
    buffer = bufnr,
    callback = function()
      M.render(bufnr)
    end,
  })
  vim.api.nvim_create_autocmd('BufEnter', {
    group = augroup,
    buffer = bufnr,
    callback = function()
      local state = buffers[bufnr]
      if not state then
        return
      end
      state.in_normal = is_normal_mode()
      if state.in_normal then
        schedule_render()
      else
        M.hide(bufnr)
      end
    end,
  })
  vim.api.nvim_create_autocmd({ 'InsertEnter', 'CmdlineEnter' }, {
    group = augroup,
    buffer = bufnr,
    callback = function()
      local state = buffers[bufnr]
      if state then
        state.in_normal = false
      end
      M.hide(bufnr)
    end,
  })
  vim.api.nvim_create_autocmd({ 'InsertLeave', 'CmdlineLeave' }, {
    group = augroup,
    buffer = bufnr,
    callback = function()
      local state = buffers[bufnr]
      if not state or state.in_normal then
        return
      end
      state.in_normal = true
      schedule_render()
    end,
  })
  vim.api.nvim_create_autocmd('ModeChanged', {
    group = augroup,
    buffer = bufnr,
    callback = function(ev)
      local state = buffers[bufnr]
      if not state then
        return
      end
      local new_mode = ev.match:match(':(.+)$') or ''
      if new_mode == 'n' then
        if not state.in_normal then
          state.in_normal = true
          schedule_render()
        end
      else
        state.in_normal = false
        M.hide(bufnr)
      end
    end,
  })
  vim.api.nvim_create_autocmd('BufWinLeave', {
    group = augroup,
    buffer = bufnr,
    callback = function()
      vim.schedule(function()
        if #vim.fn.win_findbuf(bufnr) == 0 then
          M.hide(bufnr)
        else
          M.render(bufnr)
        end
      end)
    end,
  })
  vim.api.nvim_create_autocmd({ 'BufWipeout', 'BufUnload' }, {
    group = augroup,
    buffer = bufnr,
    callback = function()
      M.clear(bufnr)
    end,
  })

  vim.schedule(function()
    M.render(bufnr)
  end)
  return true
end

return M
