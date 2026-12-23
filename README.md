# posh-blood

An open-source native desktop GUI for [POSH](https://poshtui.com), written in [Blood](https://github.com/anomalyco/blood) (`v0.0.20`).

`posh-blood` replicates the full feature set and keyboard ergonomics of the POSH terminal UI in a native GPU-rendered multi-pane desktop workspace backed by the `posh bridge` JSON-RPC 2.0 stdio subcommand.

## Features

- **Multi-pane desktop workspace** with draggable splitters: top toolbar, left Docsets/Bookmarks & Classes/Methods/Files sidebar, center Markdown reader, collapsible right-hand Document Outline, and bottom status/help bar.
- **Full POSH TUI keyboard parity** (input-safe Vim + Arrow + `Cmd/Ctrl` shortcuts):
  - `j`/`k`, `↑`/`↓`, `PgUp`/`PgDn`, `Enter` — navigate and open docsets, items, bookmarks, and search results
  - `f` — live fuzzy filter in sidebar lists
  - `/` or `Cmd/Ctrl+K` — debounced global or docset-scoped live full-text & Ruby symbol search (with `$/cancelRequest` superseding stale queries)
  - `b` / `x` — toggle or remove bookmarks (with confirmation dialog and safe flush-before-quit)
  - `Tab` / `Shift+Tab` — switch sidebar tabs (`Docsets` / `Bookmarks`), docset sections (`Classes` / `Methods` / `Files`), or toggle the Document Outline while reading
  - `/` + `n` / `N` / `p` — in-document find with gutter indicators (`>` current match, `*` match) and jump-to-block
  - `Backspace` / `←` / `→` / `Esc` — Back/Forward document history and collapse to sidebar
  - `Copy Ref`, per-code-block `Copy`, block range selection (`Click` / `Shift+Click` + `Copy Selection` / `Cmd/Ctrl+C`)
  - `Cmd/Ctrl+R` — 3-stage live documentation sync (`Check` -> `Download` -> `Import`) with cancellation and coverage summary
  - `Cmd/Ctrl+O` — switch Ruby projects (`Gemfile.lock`)
  - `Cmd/Ctrl+Shift+T` — toggle POSH Charmtone Dark and Light themes
  - `q` / `Cmd/Ctrl+Q` — quit with confirmation and pending bookmark flush
- **Rich Markdown + Ruby syntax highlighting**: headings, blockquotes, lists, GFM tables, clickable internal/external links, local docset images decoded via `pkg/image` and uploaded to GPU textures, and a custom Ruby lexer emitting `syntax.Span` tokens alongside `pkg/syntax` for other languages.

## Architecture

- **`posh bridge`** (Go, in `skatkov/posh`): persistent stdio NDJSON JSON-RPC 2.0 server exposing project loading, docset browsing, FTS5/RDoc search, document analysis/outline/link resolution, validated image loading, bookmarks, and streaming sync progress.
- **`posh-blood`** (Blood):
  - `src/bridge/` — JSON-RPC 2.0 wire types, NDJSON framing, and `LiveClient` process transport
  - `src/state/` — pure Elm `AppState`, `Msg`, `AppEffect`, navigation history, bookmarks session, search state, sync state, and timed status banner
  - `src/markdown/` — Markdown IR (`pkg/md`), Ruby syntax highlighter (`src/markdown/ruby_syntax.blood`), anchor resolution, in-document find, and block selection
  - `src/images/` — base64 + `pkg/image` decoder and GPU texture cache
  - `src/platform/` — native clipboard (`ui.WindowHost`), safe HTTP(S) URL opener (`ui.desktop` + `xdg-open` fallback), and project folder picker
  - `src/ui/` — Charmtone Dark/Light palettes, input-safe keymap, sidebar, virtualized Markdown reader, outline tree, search modal, dialogs, and workspace layout
  - `src/main.blood` — CLI argument parser (`[PATH]`, `--project`, `--posh-bin`, `--host`), `ui.app.Runner` event loop, and zero-idle-CPU bridge polling

See [PLAN.md](PLAN.md) for the complete architectural design.

## Prerequisites

- **Blood `v0.0.20`** (`blood` on `$PATH`)
- **`posh` binary** built with the `posh bridge` subcommand (discovered via `--posh-bin`, `$POSH_BIN`, or `$PATH`)
- **macOS (recommended native GPU host):** Xcode Command Line Tools 16.3+ (Metal + AppKit built in)
- **Linux:** Clang 19+ (`scripts/blood-cc.sh` handles Clang 23 `-std=gnu23` compatibility automatically). Headless builds, checks, lints, and tests work out of the box; launching a live GPU window on Linux also requires Wayland/X11/FreeType/HarfBuzz/Vulkan development headers (`wayland-devel`, `libxkbcommon-devel`, `libxcb-devel`, `freetype-devel`, `harfbuzz-devel`, `fontconfig-devel`, `vulkan-loader-devel`) and [`wgpu-native`](https://github.com/gfx-rs/wgpu-native) v29 (set `WGPU_NATIVE_PREFIX` or install to `~/.local/wgpu-native`).

## Build, Test, and Run

```sh
# Fetch locked Blood dependencies
blood pkg fetch

# Typecheck and ownership verification
BLOOD_CC="$PWD/scripts/blood-cc.sh" blood check

# Lint (0 findings)
BLOOD_CC="$PWD/scripts/blood-cc.sh" blood lint src/

# Run all unit, headless UI scene, and live posh bridge E2E tests
POSH_BIN=/path/to/posh BLOOD_CC="$PWD/scripts/blood-cc.sh" blood test

# Build native binary
BLOOD_CC="$PWD/scripts/blood-cc.sh" blood build posh_blood.main -o ./posh-blood

# Launch against a Ruby project
./posh-blood --posh-bin /path/to/posh /path/to/ruby-project
```

## License

MIT — see [LICENSE](LICENSE).
