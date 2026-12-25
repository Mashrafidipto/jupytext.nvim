# Options Reference

Every option can be set in `require('jupytext').setup(opts)`, overridden globally via `g:jupytext_<option>`, or overridden per buffer via `b:jupytext_<option>` (for read-time options such as `format`, `send_block`, `close_repl`, and `images`, set `b:jupytext_<option>` before loading the `.ipynb` file).

## Default Values

```lua
require('jupytext').setup({
  jupytext = 'jupytext',
  format = 'markdown',
  update = true,
  filetype = require('jupytext').get_filetype,
  new_template = require('jupytext').default_new_template(),
  sync_patterns = { '*.md', '*.py', '*.jl', '*.R', '*.Rmd', '*.qmd' },
  autosync = true,
  handle_url_schemes = true,
  send_block = '<leader>rb',
  close_repl = '<leader>rq',
  repl_auto_close = true,
  repl_open_cmd = 'botright vsplit | vertical resize 70',
  repl_commands = {},
  images = true,
  image_max_height = 20,
})
```

## Customization Example

```lua
require('jupytext').setup({
  send_block = '<leader>jr',
  close_repl = '<leader>jx',
  repl_auto_close = false,
  repl_open_cmd = 'botright split | resize 15',
  repl_commands = {
    py = { cmd = { 'python3' }, env = { PYTHON_BASIC_REPL = '1' }, send_mode = 'python_normalized' },
    sql = false, -- disable built-in SQL REPL and jupyter-console fallback
  },
  images = true,
  image_max_height = 15,
})
```

## Option Details

### `jupytext`

Path or command name for the `jupytext` CLI (defaults to `'jupytext'`).

### `format`

Plain text format used when converting `.ipynb` files (see `OUTPUT_FORMAT` in `jupytext --help`): `'markdown'`, `'script'`, `'auto'`, `'ipynb'` (raw JSON), or a format/extension pair such as `'md:myst'`, `'md:pandoc'`, `'py:percent'`, `'py:light'`, etc.

May also be a function `function(path, metadata) -> string` where `path` is the absolute `.ipynb` path (or `nil` for new files) and `metadata` is the decoded notebook metadata table.

### `update`

Pass `--update` to `jupytext` on save (`true` by default) to preserve existing cell outputs and metadata. When `false`, saving clears all outputs.

### `filetype`

Buffer `filetype` set after conversion. Accepts a string or `function(path, format, metadata) -> string`. The default function uses `'markdown'` for markdown/Rmd formats, `'quarto'` for `quarto`/`qmd`, `'json'` for `'ipynb'`, and `metadata.kernelspec.language` otherwise.

### `new_template`

Path to a `.ipynb` template loaded when opening a new (non-existent) `.ipynb` file. Defaults to the bundled Python template at `data/template.ipynb`.

### `sync_patterns`

Glob patterns for plain text files recognized as syncable with a sibling `.ipynb` file when `autosync = true`. Independent of which pairings exist in notebook metadata.

### `autosync`

Enable automatic `jupytext --sync` / `--set-formats` for paired notebooks, sets `autoread` on paired `.ipynb` buffers, and periodically runs `:checktime` on `CursorHold`. Saving a paired notebook while `autosync = false` unpairs it.

### `handle_url_schemes`

If `true`, registers `BufReadPost`, `BufWritePre`, and `BufWritePost` handlers to convert buffers whose names use URL schemes (such as `fugitive://` or `oil-ssh://`). See [compatibility.md](compatibility.md).

### `send_block`

Normal-mode buffer-local keymap on `.ipynb` buffers to send the code block under the cursor to Neovim's built-in terminal REPL (defaults to `'<leader>rb'`). Set to `false` or `''` to disable.

### `close_repl`

Normal-mode buffer-local keymap on `.ipynb` buffers to stop and close REPL terminal(s) opened from that buffer (defaults to `'<leader>rq'`). Set to `false` or `''` to disable. The buffer-local `:JupytextCloseRepl [lang]` command is always registered.

### `repl_auto_close`

If `true` (default), stops and closes a tracked REPL terminal when:

- The notebook buffer is deleted/wiped (`:bd` / `:bw`) and no other tracked notebook or loaded listed buffer of that language remains.
- You run `:q` / `:wq` in the notebook window and only tracked REPL windows remain on the current tabpage.

Set to `false` to keep REPLs open until closed manually via `close_repl` or `:JupytextCloseRepl`.

### `repl_open_cmd`

Ex command string (defaults to `'botright vsplit | vertical resize 70'`) or `function(repl_bufnr) -> winid` used to open the built-in REPL split.

### `repl_commands`

Table mapping language names or shorthand aliases (e.g., `'python'`, `'py'`, `'julia'`, `'r'`, `'c++'`) to custom REPL specs overriding built-in defaults. Each value may be:

- A command list: `{ 'my-repl', '--flag' }`
- A spec table: `{ cmd = { ... }, env = { ... }, send_mode = 'bracketed' | 'python_normalized' | 'plain' }`
- A list of candidate specs (first executable on `PATH` wins)
- A `function(lang, bufnr, metadata)`
- `false` to disable that language's built-in REPL and `jupyter-console` fallback

### `images`

If `true`, displays inline PNG images in `.ipynb` buffers using Neovim 0.13's experimental `vim.ui.img` API (Kitty graphics protocol). See [images.md](images.md).

### `image_max_height`

Maximum display height in terminal rows for each inline PNG image (defaults to `20`). Width scales proportionally within the window width, and height clamps to `win_height - 1`.
