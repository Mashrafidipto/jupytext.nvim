jupytext.nvim
=============

Edit [Jupyter notebook `.ipynb` files](https://jupyter.org) as plain text in Neovim via the [`jupytext` CLI](https://github.com/mwouts/jupytext), run code blocks in Neovim's built-in terminal, and preview saved PNG outputs on Neovim 0.13+.

<!-- panvimdoc-ignore-start -->

![jupytext.nvim demo](docs/demo.gif)

<!-- panvimdoc-ignore-end -->

Prerequisites
=============

- [`jupytext`](https://github.com/mwouts/jupytext) CLI (required).
- Optional: language REPLs (`ipython`/`python3`, `julia`, `R`, `node`, `lua`, etc.) or `jupyter-console` for running code blocks in the built-in terminal (see [`docs/repl.md`](docs/repl.md)).
- Optional: Neovim 0.13+ in a Kitty-graphics-compatible terminal for inline PNG images via `vim.ui.img` (see [`docs/images.md`](docs/images.md)).
- Optional: [`render-markdown.nvim`](https://github.com/MeanderingProgrammer/render-markdown.nvim) for prettier rendered markdown cells (when using `format = 'markdown'`).

Run `:checkhealth jupytext` to verify your setup.

Installation
============

### Lazy.nvim

```lua
{
  'Mashrafidipto/jupytext.nvim',
  dependencies = {
    { 'MeanderingProgrammer/render-markdown.nvim', optional = true },
  },
  opts = {}, -- see docs/options.md
}
```

### `vim.pack` (Neovim 0.12+)

```lua
vim.pack.add({
  'https://github.com/Mashrafidipto/jupytext.nvim',
  'https://github.com/MeanderingProgrammer/render-markdown.nvim', -- optional
})
require('jupytext').setup({})
```

### Manual setup

Copy `lua/jupytext.lua`, `lua/jupytext/`, and `data/template.ipynb` into your runtime directory preserving the layout, then call `require('jupytext').setup({})`.

Usage
=====

- **Open / save `.ipynb`:** opens as plain text (default `markdown`) and converts back on save while preserving outputs (`update = true`). New `.ipynb` files load from `new_template`.
- **Run a code block:** press `<leader>jb` (`send_block`) inside a fenced markdown/MyST/Quarto block or `# %%` cell to run it in Neovim's built-in terminal REPL.
- **Close the REPL:** press `<leader>jq` (`close_repl`) or run `:JupytextCloseRepl [lang]`. REPLs also auto-close on `:bd`/`:bw` and `:q` when `repl_auto_close = true`.
- **Inline PNG images (Neovim 0.13+):** displays saved `image/png` cell outputs, `attachment:` images, and local `.png` links automatically when `images = true`. Images refresh on save (`:w`), or run `:JupytextRefresh` (`:JupytextRefresh!` to reload the notebook from disk).

> [!WARNING]
> **Known image scrolling issue:** inline PNG rendering uses Neovim 0.13's experimental `vim.ui.img` API, which does not support partial cropping. When you move or scroll in a buffer and even a single row of an image leaves the window viewport (or its anchor line scrolls off the top), the entire image is hidden and re-sent when it scrolls fully back into view — causing images to pop on/off or flicker while scrolling.

Options
=======

Every option can be set via `require('jupytext').setup(opts)`, globally via `g:jupytext_<option>`, or per buffer via `b:jupytext_<option>`.

```lua
opts = {
  jupytext = 'jupytext',
  format = 'markdown',
  update = true,
  filetype = require('jupytext').get_filetype,
  new_template = require('jupytext').default_new_template(),
  sync_patterns = { '*.md', '*.py', '*.jl', '*.R', '*.Rmd', '*.qmd' },
  autosync = true,
  handle_url_schemes = true,
  send_block = '<leader>jb',
  close_repl = '<leader>jq',
  repl_auto_close = true,
  repl_open_cmd = 'botright vsplit | vertical resize 70',
  repl_commands = {},
  images = true,
  image_max_height = 20,
}
```

See [`docs/options.md`](docs/options.md) for details and customization examples.

Documentation
=============

- [`docs/options.md`](docs/options.md) — full option reference, `g:`/`b:` overrides, and customization examples
- [`docs/repl.md`](docs/repl.md) — supported languages, shorthand aliases, `jupyter-console` fallback, Python multi-line handling, and Lua API
- [`docs/images.md`](docs/images.md) — inline PNG image support, viewport/flicker warning, and Lua API
- [`docs/compatibility.md`](docs/compatibility.md) — paired files, URL schemes (`vim-fugitive`, `oil.nvim`), `gitsigns.nvim` incompatibility, development, and history
