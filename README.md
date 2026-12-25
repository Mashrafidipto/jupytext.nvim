jupytext.nvim
=============

<!-- panvimdoc-ignore-start -->

[![CI](https://github.com/goerz/jupytext.nvim/actions/workflows/ci.yml/badge.svg)](https://github.com/goerz/jupytext.nvim/actions/workflows/ci.yml)

<!-- panvimdoc-ignore-end -->

The plugin enables editing [Jupyter notebook `.ipynb` files](https://jupyter.org) as plain text files by dynamically converting them through the [`jupytext` command line tool](https://github.com/mwouts/jupytext).

It is a rewrite for Neovim of the [`jupytext.vim` plugin](https://github.com/goerz/jupytext.vim). See [History](#history) for changes relative to the original vimscript version.

<!-- panvimdoc-ignore-start -->

![jupytext.nvim screenshot](https://github.com/user-attachments/assets/70bce5c1-3f10-477c-b948-6f0f05bc8494)

<!-- panvimdoc-ignore-end -->

Prerequisites
=============

The [`jupytext` command line utility](https://github.com/mwouts/jupytext) must be installed.

Optionally, install language REPLs (e.g., `ipython`/`python3`, `julia`, `R`, `node`, `lua`, etc.) or `jupyter-console` to send code blocks directly from `.ipynb` buffers using Neovim's built-in terminal (no extra plugin required; see [Usage](#usage)).

Inline PNG image display uses Neovim 0.13's built-in experimental `vim.ui.img` API (Kitty graphics protocol); no extra image plugin is needed on supported terminals.

After following the [installation](#installation) instructions, the `:checkhealth jupytext` command can be used inside Neovim to verify the prerequisites.


Installation
============

Load the plugin via your favorite package manager. [`Lazy.nvim`](https://lazy.folke.io) is recommended.

### Lazy.nvim

Use the following plugin specification:

```lua
{
    'goerz/jupytext.nvim',
    version = '0.2.0',
    opts = {},  -- see Options
}
```

### `vim.pack` (Neovim 0.12+)

```lua
vim.pack.add({
    'https://github.com/goerz/jupytext.nvim',
})
require('jupytext').setup({})
```

### Manual setup

If you are not using a package manager, copy `lua/jupytext.lua`, `lua/jupytext/` (`health.lua`, `repl.lua`, and `image.lua`), and `data/template.ipynb` into your runtime folder (e.g., `~/.config/nvim/`), preserving the directory layout. Then, in your `init.lua` file, call `require("jupytext").setup(opts)` where `opts` is a table that may contain any of the keys listed in [Options](#options).


Options
=======

The default options are:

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
  send_block = '<leader>rb',
  close_repl = '<leader>rq',
  repl_auto_close = true,
  repl_open_cmd = 'botright vsplit | vertical resize 70',
  repl_commands = {},
  images = true,
  image_max_height = 20,
}
```

Every option can be configured in `require('jupytext').setup(opts)`, overridden globally via `g:jupytext_<option>`, or overridden per buffer via `b:jupytext_<option>` (for read-time options such as `format`, `send_block`, `close_repl`, and `images`, set `b:jupytext_<option>` before loading the `.ipynb` file).

Example customizing keybindings, REPL layout/commands, and images:

```lua
require('jupytext').setup({
  send_block = '<leader>jr',
  close_repl = '<leader>jx',
  repl_auto_close = false,
  repl_open_cmd = 'botright split | resize 15',
  repl_commands = {
    py = { cmd = { 'python3' }, env = { PYTHON_BASIC_REPL = '1' }, send_mode = 'python_normalized' },
    sql = false, -- disable built-in SQL REPL / jupyter-console fallback
  },
  images = true,
  image_max_height = 15,
})
```

#### `jupytext`

The `jupytext` command to use. If `jupytext` is not on your `PATH`, you could set an absolute path here. Can also be set via a `b:jupytext_jupytext` variable.

#### `format`

The plain text format to use. See the description of `OUTPUT_FORMAT` in `jupytext --help`: `'markdown'` or `'script'`, or a file extension: `'md'`, `'Rmd'`, `'jl'`, `'py'`, `'R'`, …, `'auto'` (script extension matching the notebook language), or a combination of an extension and a format name, e.g., `'md:myst'`, `'md:markdown'`, `'md:pandoc'`, or `'py:percent'`, `'py:light'`, `'py:sphinx'`, `'py:hydrogen'`.

Using `format='ipynb'` loads and writes the file in the original `json` format.

The `format` option may also be given as a function that calculates the `format` from two arguments:

- `path`: the absolute path to the `.ipynb` file being loaded
- `metadata`: a table with metadata information from the original JSON data in the `.ipynb` file. Of particular interest may be the field `metadata.jupytext.formats` if one wanted to implement something where paired notebooks would preferentially use the paired format instead of a common default value.

To set the `format` option temporarily on a per-buffer basis, set `b:jupytext_format` and reload the file.

#### `update`

Whether or not to use the `--update` flag to `jupytext`. If `true` (recommended), this preserves existing outputs in the edited `.ipynb` file. If `false`, every save clears all outputs from the underlying file.

This can be temporarily overridden with a `b:jupytext_update` variable.

#### `filetype`

The buffer `filetype` setting to use after loading the file, which determines syntax highlighting, etc. Can be given as a string, or more commonly as a function that returns a string after receiving three arguments:

- `path`: the absolute path to the `.ipynb` file being loaded
- `format`: the value of the `format` option
- `metadata`: a table with metadata information from the original JSON data in the `.ipynb` file. This should contain, e.g., the notebook language in `metadata.kernelspec.language`

The default function used for this setting uses `"markdown"` for markdown formats, and the value of `metadata.kernelspec.language` otherwise. Like the previous options, `b:jupytext_filetype` is available to temporarily override the choice of filetype.

#### `new_template`

When editing a new (non-existing) `.ipynb` file, a `template.ipynb` file to load into the buffer. The default built-in template is for a Python notebook. While it is possible to manually edit the YAML header to change the kernel and/or language, if you primarily work with non-Python notebooks, it might be useful to set a custom template.

#### `sync_patterns`

Patterns for plain text files that should be recognized as "syncable". If `autosync=true` (see below), and if, for a file matching the patterns, there also exists a file with an `.ipynb` extension, autocommands will be set up for `jupytext --sync` to be called before loading the file and after saving the file. This also periodically calls the `:checktime` function in the background to determine whether the file has changed on disk (by a running Jupyter server, presumably), and reloads it when appropriate.

Note that `sync_patterns` only determines for which plain text files the appropriate autocommands will be set up in Neovim. The setting is independent of which Jupytext pairings are active, which is in the metadata for the `.ipynb` files. All linked files will automatically be kept in sync. Likewise, when editing `.ipynb` files directly, _all_ linked files will be kept in sync automatically if `autosync=true`, irrespective of `sync_patterns`.

#### `autosync`

If `true` (recommended), enable automatic synchronization for files paired via the Jupytext plugin (the plugin for Jupyter Lab). For `.ipynb` files, this checks if the notebook is paired to any plain text files. If so, it will call `jupytext --sync` before loading the file and after saving it, to ensure all files are being kept in sync. It will also periodically check whether the `.ipynb` file has changed on disk and reload it if necessary, setting the [`autoread`](https://neovim.io/doc/user/options.html#'autoread') option for the current buffer.

#### `handle_url_schemes`

If `true`, set up [`BufReadPost`](https://neovim.io/doc/user/autocmd.html#BufReadPost), [`BufWritePre`](https://neovim.io/doc/user/autocmd.html#BufWritePre), and [`BufWritePost`](https://neovim.io/doc/user/autocmd.html#BufWritePost) handlers for buffers with a URL scheme name (like `oil-ssh://hostname/path/to/file.ipynb`). This converts the buffer content from and to the `ipynb` representation under the assumption that some other plugin is responsible for reading and writing the buffer. See [Compatibility](#compatibility) for details.

#### `send_block`

Normal-mode buffer-local keymap set on `.ipynb` buffers to send the code block under the cursor to Neovim's built-in terminal REPL (defaults to `'<leader>rb'`). Set to `false` (or `''`) to disable the mapping, or to another key string to remap it. Can also be overridden per buffer with `b:jupytext_send_block` before loading the file.

#### `close_repl`

Normal-mode buffer-local keymap set on `.ipynb` buffers to stop and close REPL terminal(s) opened from that buffer (defaults to `'<leader>rq'`). Set to `false` (or `''`) to disable the mapping. Can also be overridden per buffer with `b:jupytext_close_repl`. The buffer-local `:JupytextCloseRepl [lang]` command is also always available.

#### `repl_auto_close`

If `true` (default), automatically stop and close a REPL terminal opened via `send_block` when:

- The notebook buffer is deleted/wiped (`:bd` / `:bw`) and no other tracked notebook or loaded buffer of that language is using the REPL.
- You run `:q` / `:wq` in the notebook window and only tracked REPL windows remain on the current tabpage.

Set to `false` to leave REPL terminals running until you close them manually with `close_repl` / `:JupytextCloseRepl`, or override per buffer with `b:jupytext_repl_auto_close`.

#### `repl_open_cmd`

Command string (defaults to `'botright vsplit | vertical resize 70'`) or `function(repl_bufnr)` returning a window ID used to open the built-in REPL split. Can be overridden per buffer with `b:jupytext_repl_open_cmd`.

#### `repl_commands`

Optional table mapping language names or shorthand aliases (e.g., `'python'`, `'py'`, `'julia'`, `'r'`, `'c++'`) to custom REPL specs overriding the built-in defaults. Each value can be a command list (`{ 'my-repl', '--flag' }`), a spec table (`{ cmd = { ... }, env = { ... }, send_mode = 'bracketed' | 'python_normalized' | 'plain' }`), a list of candidate specs, a `function(lang, bufnr, metadata)`, or `false` to disable that language's built-in REPL and `jupyter-console` fallback.

#### `images`

If `true`, display inline PNG images inside `.ipynb` buffers using Neovim 0.13's built-in `vim.ui.img` API (experimental, Kitty graphics protocol). Has no effect on older Neovim versions or terminals without Kitty graphics support. Can be overridden per buffer with `b:jupytext_images`.

#### `image_max_height`

Maximum display height in terminal rows for each inline PNG image (defaults to `20`). Width scales proportionally while staying within the current window width. Can be overridden per buffer with `b:jupytext_image_max_height`.


Usage
=====

When opening an `.ipynb` file, this plugin will inject itself into the loading process (on [`BufReadCmd`](https://neovim.io/doc/user/autocmd.html#BufReadCmd)) and convert the `json` data in the file to a plain text format by piping it through `jupytext` using the `format` set in [Options](#options).

On saving (on [`BufWriteCmd`](https://neovim.io/doc/user/autocmd.html#BufWriteCmd)), the original `.ipynb` file will be updated by piping the content of the current buffer back into `jupytext`. With the default `update` setting, this will keep existing outputs and metadata in the notebook. When saving the buffer to a new file, it will be converted if the filename has an `.ipynb` extension. Otherwise, the buffer will be written unchanged.

Files that have a URL scheme in their name are converted in a less efficient manner based on their buffer content, if `handle_url_schemes = true`. See [Compatibility](#compatibility) for details.

### Sending code blocks to the built-in terminal

Place your cursor inside a code cell in an `.ipynb` buffer and press `<leader>rb` (configurable via `send_block`) to open a REPL split in Neovim's built-in terminal and send that cell to it. Press `<leader>rq` (configurable via `close_repl`) or run `:JupytextCloseRepl [lang]` to close the REPL terminal.

- **Markdown formats (`format = 'markdown'`, `md:myst`, `qmd`):** sends only the lines strictly between the surrounding ```` ``` ```` or `~~~` fences (never the fence lines themselves) and routes the block using the fence's language tag (falling back to `metadata.kernelspec.language` when omitted or for MyST `{code-cell}` blocks). Quarto/RMarkdown chunk headers such as `{python, echo=FALSE}` are supported.
- **Script percent format (`# %%`):** sends the lines in the current code cell and skips `# %% [markdown]` / `# %% [raw]` cells.
- **Languages & shorthand aliases:** includes built-in defaults for Python (`ipython` / `ptipython` / `ptpython` / `python3` / `python`), Julia, R, JavaScript, TypeScript, Ruby, Lua, Sh/Bash/Zsh/Fish/Csh/Tcsh/PowerShell, Rust, Go, C/C++ (`cling`), C#, F#, Java (`jshell`), Kotlin, Scala, Groovy, Haskell, OCaml, Elixir, Erlang, Clojure, Scheme, Racket, Common Lisp, Hy, Janet, Fennel, Perl, PHP, Swift, Prolog, Forth, Tcl, Octave/MATLAB, SQL, Maxima, Stata, Wolfram, Nix, and Fortran, plus common aliases (`py`/`py3`/`ipython*`/`python*` -> `python`, `jl` -> `julia`, `js`/`node` -> `javascript`, `ts` -> `typescript`, `rb` -> `ruby`, `rs` -> `rust`, `bash`/`shell` -> `sh`, `c++`/`cxx`/`cc` -> `cpp`, `cs`/`c#` -> `csharp`, `fs`/`f#` -> `fsharp`, `kt` -> `kotlin`, `sc` -> `scala`, `hs` -> `haskell`, `ml` -> `ocaml`, `ex`/`exs` -> `elixir`, `erl` -> `erlang`, `clj`/`cljs`/`cljc` -> `clojure`, `scm` -> `scheme`, `rkt` -> `racket`, `cl` -> `lisp`, `pl` -> `perl`, `ps1`/`pwsh` -> `powershell`, `m`/`matlab` -> `octave`, `sqlite`/`sqlite3` -> `sql`, `f90`/`f95`/`f03` -> `fortran`, `mma`/`mathematica`/`wl` -> `wolfram`, `lean4` -> `lean`, etc.).
- **Any other Jupyter kernel:** if no built-in or `repl_commands` executable is found, falls back to `jupyter-console --kernel <name>` using the notebook's `kernelspec` or `jupyter kernelspec list --json`.
- **Python multi-line handling:** uses bracketed paste for `ipython` / `ptipython` / `ptpython` (preserving blank lines inside classes and functions) and automatic block normalization for plain `python3` / `python` (with `PYTHON_BASIC_REPL=1`).

You can also control REPLs directly from Lua via `require('jupytext.repl').send_block()`, `require('jupytext.repl').close(bufnr, lang)`, and `require('jupytext.repl').close_all()`.

### Displaying PNG images (Neovim 0.13+)

On Neovim 0.13+ in a terminal supporting the Kitty graphics protocol (check with `:checkhealth jupytext`), `jupytext.nvim` automatically reserves blank virtual lines and renders PNG images via `vim.ui.img` for:

- **Code cell outputs:** `image/png` entries in `execute_result` / `display_data` outputs of the `.ipynb` JSON, placed below the corresponding code cell (in both markdown fenced formats and `# %%` percent format).
- **Markdown attachments:** `![alt](attachment:name.png)` references backed by `cell.attachments[name]['image/png']`.
- **Local PNG links:** `![alt](path/to/image.png)` links in markdown cells (resolved relative to the notebook directory).

Because `vim.ui.img` is experimental and does not yet support partial cropping, an image is temporarily hidden while it is scrolled partially outside the window viewport and automatically shown again when fully visible. Note that `jupytext.nvim` only displays saved `image/png` outputs read from the `.ipynb` JSON when opening the file; executing code in the built-in terminal REPL does not write new outputs back into the notebook. You can manage display manually from Lua via `require('jupytext.image').render(bufnr)`, `require('jupytext.image').hide(bufnr)`, and `require('jupytext.image').clear(bufnr)`.


Paired Files
============

While the Jupytext project provides the command line utility `jupytext` used by this plugin for on-the-fly conversion between `.ipynb` and plain text formats, its _primary_ purpose is to provide a plugin for Jupyter to _pair_ `.ipynb` files with one or more text files that are easier to manage in version control.

The intent of the original `jupytext.vim` plugin was to edit `.ipynb` files _not_ paired in such a way, and not loaded in an active Jupyter session. With this rewritten version of the plugin, `jupytext.nvim` now supports editing `.ipynb` files with Neovim if they are paired in Jupyter, and, at least in principle, even while the notebooks are actively loaded in a running Jupyter server. For this to work, the `autosync` option must be set to `true` (default, see [Options](#options)). This automatically handles the update of any paired files and watches for modifications of the file on disk while it is being edited. Saving a paired file while `autosync = false` will unpair it.

<!-- panvimdoc-ignore-start -->

Even though editing files that are also actively loaded in Jupyter _works_, it might still be preferable to close the file in Jupyter first. The support in Jupyter for detecting external changes is not quite as good. You will have to manually reload files after saving them in Neovim. In the future, it might be possible to [combine the Jupytext plugin for Jupyter with its real-time-collaboration plugin](https://github.com/jupyterlab/jupyter-collaboration/issues/214), which would alleviate this concern.

<!-- panvimdoc-ignore-end -->


Compatibility
=============

The `jupytext.nvim` plugin has some compatibility with other plugins that read and write files via a URL scheme. For example:

- [vim-fugitive](https://github.com/tpope/vim-fugitive) uses `fugitive://` URL schemes internally. With `handle_url_schemes = true` in [Options](#options), it should be possible to, e.g., use `:Gvdiffsplit` and stage changes for an `.ipynb` file using a plain text representation.
- [oil.nvim](https://github.com/stevearc/oil.nvim) uses an `oil-ssh://` URL scheme for [editing files over SSH](https://github.com/stevearc/oil.nvim?tab=readme-ov-file#ssh). The `jupytext.nvim` plugin should be able to translate the buffer to and from plain text transparently.

This relies on the plugins' implementation of `BufReadCmd` and `BufWriteCmd` handlers that explicitly trigger `BufReadPost`, `BufWritePre` and `BufWritePost` autocommands, as the above plugins do.

For local `.ipynb` files where `jupytext.nvim` handles `BufReadCmd` and `BufWriteCmd`, it will likewise trigger `BufReadPost`, `BufWritePre` and `BufWritePost` autocommands. This allows for further customization and potential integration with other plugins.

In general, compatibility with other plugins should be considered experimental.

The `jupytext.nvim` plugin is not compatible with [`gitsigns.nvim`](https://github.com/lewis6991/gitsigns.nvim). It is best to deactivate `gitsigns` for `.ipynb` files via the `on_attach` callback in that plugin's `opts` (see `:help gitsigns-config-on_attach`):

```lua
require('gitsigns').setup{
  …
  on_attach = function(bufnr)
    if vim.api.nvim_buf_get_name(bufnr):match('%.ipynb$') then
      -- Do not attach for .ipynb file, since these are converted
      -- with jupytext.nvim
      return false
    end
  end,
}
```

<!-- panvimdoc-ignore-start -->


Development
===========

During development, `make` can be used locally to apply the Lua code style, generate the documentation, and run the tests. See `make help` for details.

Pushing commits to GitHub verifies the code formatting, the tests, and that the documentation is up-to-date via GitHub Actions.

### Documentation

The documentation for the plugin is maintained in this `README` file. This must be kept in sync with the [vim help format](doc/jupytext.txt). Running `make doc` locally regenerates the Vim help file from the current `README` to ensure this. The conversion relies on [`pandoc`](https://pandoc.org) and a number of [custom filters](.panvimdoc/scripts/) adapted from [`kdheepak/panvimdoc`](https://github.com/kdheepak/panvimdoc). See [its documentation](https://raw.githubusercontent.com/kdheepak/panvimdoc/refs/heads/main/doc/panvimdoc.md) for details on the recommended markdown syntax to use.

GitHub Actions will check that the `README` and the Vim help file are in sync.


### Testing

This plugin uses the [`plenary.nvim` test framework](https://github.com/nvim-lua/plenary.nvim/blob/master/TESTS_README.md). Tests are organized in `tests/*_spec.lua` files, and can be run by executing the `./run_tests.sh` script. This also happens automatically on GitHub Actions with each push.

To run just a single test file during development, it may be helpful to use the `:PlenaryBustedFile %` command from inside the Neovim session editing the test file.

<!-- panvimdoc-ignore-end -->


History
=======

### v0.2.0 (2024-12-28)

* Added: ability to create new `.ipynb` files. These are created from a template file that can be configured via the `new_template` option.
* Added: ability to translate buffer content for files with URL schemes (`handle_url_schemes` option). This enables, e.g., compatibility with [vim-fugitive](https://github.com/tpope/vim-fugitive).

### v0.1.0 (2024-12-18)

Initial release; Rewrite of [`jupytext.vim`](https://github.com/goerz/jupytext.vim). The new plugin targets Neovim and has been rewritten in Lua to avoid restrictions of the old plugin:

- Avoid the use of temporary files in the same folder as the `.ipynb` files potentially clashing with paired scripts.
- Added support for obtaining the notebook language from its metadata, enabling use of the "script" and "auto" format.
- Added support for automatic synchronization with paired files.
