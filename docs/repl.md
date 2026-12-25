# Built-in Terminal REPL

`jupytext.nvim` runs notebook code blocks directly in Neovim's built-in terminal (using `jobstart(..., { term = true })` on Neovim 0.11+ with a `termopen()` fallback for Neovim 0.10). No external REPL plugin is required.

## Usage

- Press `<leader>rb` (configurable via `send_block`) inside a code cell to send it to the matching REPL split. Focus stays in the notebook window, REPL output auto-scrolls, and hidden live REPL buffers reopen automatically.
- Press `<leader>rq` (configurable via `close_repl`) or run `:JupytextCloseRepl [lang]` to close opened REPL terminal(s).
- Lua API:
  - `require('jupytext.repl').send_block(bufnr, metadata)`
  - `require('jupytext.repl').close(bufnr, lang)`
  - `require('jupytext.repl').close_all()`

## Cell Detection

- **Markdown formats (`markdown`, `md:myst`, `qmd`):** sends only the lines strictly between surrounding ```` ``` ```` or `~~~` fences (never the fence lines themselves) and routes using the fence's language tag, falling back to `metadata.kernelspec.language` when omitted or for MyST `{code-cell}` blocks. Quarto/RMarkdown chunk headers such as `{python, echo=FALSE}` are supported.
- **Script percent format (`# %%`):** sends lines in the current code cell and skips `# %% [markdown]` / `# %% [raw]` cells.

## Python Multi-line Handling

- **`ipython` / `ptipython` / `ptpython` / `jupyter-console`:** uses bracketed paste mode, preserving blank lines inside classes and functions.
- **Plain `python3` / `python`:** launches with `PYTHON_BASIC_REPL=1` and normalizes blocks (strips blank lines outside triple-quoted strings, closes indented blocks before unindented statements, and appends a trailing blank line when ending on an indented line).

## Supported Languages

First executable found on `PATH` wins (override any entry via `opts.repl_commands` — see [options.md](options.md)):

| Language | Default executables |
| --- | --- |
| `python` | `ipython --no-autoindent --no-confirm-exit`, `ptipython`, `ptpython`, `python3`, `python` |
| `julia` | `julia -q` |
| `r` | `radian`, `R --quiet --no-save` |
| `javascript` | `deno repl`, `bun repl`, `node` |
| `typescript` | `deno repl`, `bun repl`, `ts-node` |
| `ruby` | `pry`, `irb` |
| `lua` | `lua`, `luajit` |
| `sh` | `bash`, `sh` |
| `zsh` / `fish` / `csh` / `tcsh` | `zsh`, `fish`, `csh`, `tcsh` |
| `powershell` | `pwsh`, `powershell` |
| `rust` | `evcxr` |
| `go` | `gore`, `yaegi` |
| `c` / `cpp` | `cling` |
| `csharp` | `csharp`, `dotnet-script` |
| `fsharp` | `dotnet fsi`, `fsi` |
| `java` | `jshell` |
| `kotlin` | `kotlinc` |
| `scala` | `scala`, `amm` |
| `groovy` | `groovysh` |
| `haskell` | `ghci` |
| `ocaml` | `utop`, `ocaml` |
| `elixir` | `iex` |
| `erlang` | `erl` |
| `clojure` | `clj`, `lein repl`, `clojure` |
| `scheme` | `guile`, `csi`, `scheme` |
| `racket` | `racket` |
| `lisp` | `sbcl`, `clisp` |
| `hy` / `janet` / `fennel` | `hy`, `janet`, `fennel` |
| `perl` | `perl -de 1` |
| `php` | `psysh`, `php -a` |
| `swift` | `swift repl` |
| `prolog` | `swipl`, `gprolog` |
| `forth` | `gforth` |
| `tcl` | `tclsh` |
| `octave` | `octave-cli --quiet`, `octave --quiet` |
| `sql` | `sqlite3`, `psql`, `mysql` |
| `maxima` | `maxima --very-quiet` |
| `stata` | `stata` |
| `wolfram` | `wolframscript` |
| `nix` | `nix repl` |
| `fortran` | `lfortran` |

### Shorthand Aliases

Common fence tags normalize automatically: `py`/`py2`/`py3`/`py<n>`/`ipython*`/`python*` → `python`, `jl` → `julia`, `rstats`/`rscript` → `r`, `js`/`mjs`/`cjs`/`jsx`/`node`/`nodejs` → `javascript`, `ts`/`mts`/`cts`/`tsx` → `typescript`, `rb` → `ruby`, `rs` → `rust`, `golang` → `go`, `bash`/`shell`/`posix` → `sh`, `c++`/`cxx`/`cc` → `cpp`, `cs`/`c#` → `csharp`, `fs`/`f#` → `fsharp`, `kt` → `kotlin`, `sc` → `scala`, `hs` → `haskell`, `ml` → `ocaml`, `ex`/`exs` → `elixir`, `erl` → `erlang`, `clj`/`cljs`/`cljc`/`edn` → `clojure`, `scm` → `scheme`, `rkt` → `racket`, `cl`/`common-lisp`/`commonlisp` → `lisp`, `pl` → `perl`, `ps1`/`pwsh` → `powershell`, `m`/`matlab` → `octave`, `sqlite`/`sqlite3` → `sql`, `swipl` → `prolog`, `fth` → `forth`, `tclsh` → `tcl`, `lean4` → `lean`, `mma`/`mathematica`/`wl` → `wolfram`, `f90`/`f95`/`f03` → `fortran`, `fnl` → `fennel`.

### `jupyter-console` Fallback

If no built-in or `repl_commands` executable is found and `jupyter-console` is installed, `jupytext.nvim` falls back to `jupyter-console --kernel <name>` using `metadata.kernelspec` or a cached `jupyter kernelspec list --json` lookup.
