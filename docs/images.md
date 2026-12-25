# Inline PNG Images (Neovim 0.13+)

On Neovim 0.13+ in a terminal supporting the Kitty graphics protocol (verify with `:checkhealth jupytext`), `jupytext.nvim` reserves blank virtual lines and renders PNG images via Neovim's built-in `vim.ui.img` API.

> **Warning:** `vim.ui.img` is experimental and does not support partial cropping. When you move or scroll in a buffer, if an anchor line scrolls off the top or **even one row** of an image leaves the window viewport, the entire image is deleted and hidden — then re-transmitted when it scrolls fully back into view. This causes images to pop on/off and may flicker during scrolling.

Images are automatically hidden while editing in Insert or Replace mode (`InsertEnter`) and shown again when returning to Normal mode (`InsertLeave`).

## Supported Sources

- **Code cell outputs:** `image/png` entries in `execute_result` / `display_data` outputs from the `.ipynb` JSON, anchored below each code cell (in both markdown fenced formats and `# %%` percent format).
- **Markdown attachments:** `![alt](attachment:name.png)` backed by `cell.attachments[name]['image/png']`.
- **Local PNG links:** `![alt](path/to/image.png)` in markdown cells, resolved relative to the notebook directory (URLs and links inside code fences are ignored).

Only saved `image/png` outputs read from the `.ipynb` JSON when opening the file are displayed; running code in the built-in terminal REPL does not write new outputs back into the notebook.

## Configuration & Lua API

- `images` (default `true`): enable/disable inline PNG rendering.
- `image_max_height` (default `20`): max height in terminal rows (scales width proportionally and clamps to `win_height - 1`).
- Manual control:
  - `require('jupytext.image').render(bufnr)`
  - `require('jupytext.image').hide(bufnr)`
  - `require('jupytext.image').clear(bufnr)`
