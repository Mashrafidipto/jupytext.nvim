# Paired Files, Compatibility & Development

## Paired Files

`jupytext.nvim` supports editing `.ipynb` files paired with plain text files via the Jupytext Jupyter plugin. With `autosync = true` (default), it calls `jupytext --sync` / `--set-formats` around reads and writes, sets `autoread`, and checks for external modifications on `CursorHold`. Saving a paired notebook with `autosync = false` unpairs it.

Even though editing notebooks loaded in a running Jupyter server works in principle, you will still need to reload the notebook manually in Jupyter after saving in Neovim.

## URL-Scheme Compatibility

With `handle_url_schemes = true`, `jupytext.nvim` registers `BufReadPost`, `BufWritePre`, and `BufWritePost` handlers for URL-scheme buffers (such as `fugitive://` from [vim-fugitive](https://github.com/tpope/vim-fugitive) and `oil-ssh://` from [oil.nvim](https://github.com/stevearc/oil.nvim)) to convert buffer contents in place. Compatibility with other plugins is experimental.

For local `.ipynb` files, `jupytext.nvim` triggers `BufReadPre`, `BufReadPost`, `BufWritePre`, and `BufWritePost` around conversion.

## `gitsigns.nvim` Incompatibility

`jupytext.nvim` is not compatible with [`gitsigns.nvim`](https://github.com/lewis6991/gitsigns.nvim). Disable `gitsigns` for `.ipynb` buffers in its `on_attach` callback:

```lua
require('gitsigns').setup({
  on_attach = function(bufnr)
    if vim.api.nvim_buf_get_name(bufnr):match('%.ipynb$') then
      return false
    end
  end,
})
```

## Development & Testing

- `make codestyle`: format Lua files with `stylua`.
- `make doc`: regenerate `doc/jupytext.txt` from `README.md` using `pandoc` and `.panvimdoc/`.
- `make test` (or `./run_tests.sh`): run the `plenary.nvim` test suite (`tests/*_spec.lua`).
- Single test file in Neovim: `:PlenaryBustedFile %`.

## History

### v0.2.0 (2024-12-28)

- Added creating new `.ipynb` files from `new_template`.
- Added URL-scheme buffer conversion (`handle_url_schemes`).

### v0.1.0 (2024-12-18)

- Initial Lua rewrite of [`jupytext.vim`](https://github.com/goerz/jupytext.vim) avoiding temporary files beside `.ipynb` files, adding notebook language metadata detection, and adding automatic paired-file syncing.
