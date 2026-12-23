# POSH Blood GUI — Architecture & Implementation Plan

> **Repository:** `../posh-blood` (MIT-licensed open-source desktop GUI for [POSH](https://github.com/skatkov/posh))  
> **Language & UI Stack:** [Blood](https://github.com/anomalyco/blood) (`v0.0.20+`, native GPU `pkg/ui`, `ui.app.Runner`, `pkg/md`, `pkg/image`, `pkg/fuzzy`, `pkg/jsonrpc`, `pkg/syntax`)  
> **Backend Bridge:** Hidden `posh bridge` subcommand in `skatkov/posh` speaking newline-delimited JSON-RPC 2.0 (NDJSON) over stdio  
> **Target Platforms:** macOS (Metal, arm64) and Linux (Vulkan/`wgpu-native` v29, Wayland & X11/XCB)

---

## 1. Goal & Scope

Build an open-source, native, GPU-accelerated desktop GUI for **POSH** in the **Blood** programming language (`../posh-blood`) that replicates **100% of the functionality available in the POSH TUI** (`posh/tui/`), presented in a fast **multi-pane desktop workspace** while preserving full **Vim + Arrow keyboard parity**.

All Ruby/Gemfile resolution, SQLite storage, Ruby-aware symbol & FTS5 passage search, Trove sync/authentication, rooted document/image security checks, and `.posh/bookmarks` file locking remain inside the Go `posh` binary and are exposed to `posh-blood` through a thin, persistent, UI-agnostic **stdio JSON-RPC 2.0 bridge (`posh bridge`)**.

### Design Principles

1. **Zero duplicated business logic:** `posh-blood` never touches SQLite, `Gemfile.lock`, `.posh/bookmarks`, Trove HTTP endpoints, or raw docset filesystem paths directly. Every data, search, link-resolution, image-read, bookmark, and sync operation flows through `posh bridge`.
2. **Full TUI feature parity:** Every workflow, shortcut, confirmation modal, empty state, warning notice, and edge case in `posh/tui/` has an explicit equivalent in `posh-blood`.
3. **Desktop ergonomics + keyboard-first speed:** A resizable 3-pane workspace (Left Sidebar · Center Document Reader · Right Outline) with a top search/project toolbar, clickable links, inline images, text selection, and smooth mouse/trackpad scrolling—without sacrificing single-keystroke Vim/TUI workflows.
4. **Effect-driven testability:** Blood's typed effect system (`service Bridge`, `ui.FakeShell`, `ui.OutlineText`, `ui.app.Runner.open_headless`) allows deterministic, windowless testing of the entire GUI state machine and frame rendering, while Go enforces `AGENTS.md`'s 100.0% statement coverage and 100% Gooze mutation coverage on the bridge.
5. **Non-breaking `posh` contract:** `posh bridge` is registered with `Hidden: true`, preserving all existing POSH CLI `--help`, output formats, and MCP tool descriptions unchanged.

---

## 2. Complete TUI → GUI Feature Parity Matrix

Every feature in `posh/tui/` is mapped below to its bridge RPC and Blood GUI representation.

| # | POSH TUI Feature (`posh/tui/`) | Go Bridge Endpoint(s) | `posh-blood` GUI Implementation |
|---|---|---|---|
| 1 | **Project loading** (`cmd/root.go`, `gemfile.go`): `--project PATH` / cwd, `Gemfile.lock`, `.ruby-version`, `ruby --version`, Ruby + Gems + GitHub-pinned gems | `project/open` | CLI arg (`posh-blood [PATH]` / `--project PATH`), toolbar project switcher (macOS native folder picker via `ui.desktop.open_files`; Linux/macOS path picker + recent projects), automatic reload when `Gemfile.lock` changes |
| 2 | **Docsets list** (`tui/gemfile.go`): installed project docsets sorted alphabetically by library name, showing `kind`, `name`, `version` | `project/open` | Left sidebar **Docsets** tab using virtualized `ui.VList`, displaying kind badge (`api`/`guide`), library name, and version |
| 3 | **Live list filtering** (`f` key, `tui/gemfile.go`, `docsets.go`, `gemfile_bookmarks.go`): filter libraries, docset entries, or bookmarks with highlighted matches and selection restore on clear | Client-side via `pkg/fuzzy` (`Matcher.rank_lines` + `match_indices`) | Inline filter bar in sidebar (`f` focuses, `Esc` clears and restores selection), highlighted matching characters |
| 4 | **Empty states & first-run sync prompt** (`tui/gemfile.go`): load error, empty `Gemfile.lock`, no docsets installed (`Sync docsets now? [Yes/No]`), post-sync empty state | `project/open`, `sync/start` | Context-specific empty-state panels in sidebar/reader; automatic interactive `Sync docsets now? [Yes / No]` prompt when `libraries > 0 && installed == 0` |
| 5 | **In-app documentation sync** (`tui/sync.go`): 3-stage progress (`Check coverage` → `Download` → `Import/index`) with `○`/`…`/`✔` markers, live stage titles, cancellation, partial-failure warnings, auto-reload of docsets & bookmarks | `sync/start`, `sync/cancel`, notifications `sync/progress` & `sync/finished` | Modal/drawer progress view (plus toolbar **Sync** button & shortcut to refresh anytime), live 3-stage checklist with Blood `ui.kit.progress` / animated indicator, Cancel button, and automatic reload of docsets + bookmarks on finish |
| 6 | **Bookmarks tab** (`tui/gemfile_bookmarks.go`): reads `.posh/bookmarks`, shows title, library name, status (`available` / `unavailable` / `error`), open bookmark, warn when library not in `Gemfile.lock` or docset/page unavailable | `bookmarks/list`, `document/open` | Left sidebar **Bookmarks** tab (`Tab` / click), filterable, availability badges, open on click/`Enter`, toast warnings on missing library or unavailable docset |
| 7 | **Bookmark toggle & removal** (`tui/bookmark_session.go`, `gemfile_bookmarks.go`): `b` toggles bookmark in docset list, search results, or open document; serialized per-entry writes; `b`/`x` in bookmarks tab opens `Remove bookmark? [y/N]` modal; pending writes flush before quit | `bookmarks/set` | Star toggle button in reader header + `b` shortcut in docset list, search results, and reader; `b`/`x`/trash icon in Bookmarks tab triggers confirmation modal; faithful Blood port of `bookmarkSession` queue + quit-flush |
| 8 | **Docset contents browser** (`tui/docsets.go`): excludes `Constant` & `Attribute`; splits into **Classes** (`Class`/`Module`), **Methods** (`::class` for `#method-c-`, `#instance` with owner subtitle, sorted stripping `#`/`::`), **Files**; guides show only **Files** without redundant tabs and wrap long titles | `docset/contents` | Sidebar drill-down (or expanded docset view) with `ui.kit.tabs` (`Classes` / `Methods` / `Files`; hidden for single-section guides), filterable, bookmarkable (`b`), and docset-scoped search (`/`) |
| 9 | **Global & docset-scoped search** (`tui/search.go`): 75ms debounce, in-flight cancellation, up to 200 ranked hits, title match highlights, metadata (`name version kind · type`), RDoc passage snippet preview with byte-range match highlights, `ErrSearchIndexIncomplete` partial-index warning | `search/query`, `$/cancelRequest` | Top search bar (`Cmd/Ctrl+K` or `/`) + Search Results panel/overlay with scope toggle (`All libraries` vs current docset), 75ms `cmds.after` debounce, `$/cancelRequest` on superseded keystrokes, highlighted titles + snippets, `b` to bookmark hit, `Enter`/click to open |
| 10 | **Rich Markdown document reader** (`tui/viewer.go`, `viewer_markdown.go`): CommonMark + GFM (headings, paragraphs, emphasis, strikethrough, inline code, links, fenced code blocks with syntax highlighting, blockquotes, lists, task lists, tables, definition lists, rules) | `document/open` | Center GPU-rendered Markdown reader built on `pkg/md` (`md.parse_events` GFM) + `pkg/syntax` + custom **Ruby/ERB/Gemfile highlighter** + `ui.VList` virtualized blocks, with Copy buttons on fenced code blocks |
| 11 | **Local inline images** (`tui/viewer_images.go`, `internal/docsets/images.go`): safe rooted reads inside docset (10 MiB / 16 MP cap), skips images in tables/nested images, scales to viewport | `document/open` (image manifest), `document/read_image` | Pure-Blood `pkg/image.decode` (PNG/JPEG/GIF/WebP) → RGBA8 uploaded via `Window.upload_image` → rendered inline with `v.image`, aspect-preserving fit, per-document LRU texture cache with `Window.release_image` cleanup |
| 12 | **Clickable links & navigation stack** (`tui/viewer_documents.go`, `browser.go`): `#fragment` jump (headings & `<a id="...">` HTML anchors), relative `.md` (+ optional `#fragment`) push onto stack, `http://`/`https://` open in system browser, missing anchor error | `document/resolve_link`, `document/open` | Clickable inline link runs in reader: same-doc scrolls smoothly via `VList.scroll_to` and syncs Outline; relative `.md` pushes onto nav stack (with desktop **Back** + **Forward** history, `Backspace` pops 1 level, `Esc` collapses stack); external URL opens system browser |
| 13 | **Document outline / tree** (`tui/viewer_outline.go`, `viewer_tree.go`): hierarchical heading tree (`OutlineBranches`) when `len > 1` or single non-H1 heading; click/`Enter` jumps to heading; synced on fragment jump | `document/open` (`headings`, `targets`) | Collapsible right-hand **Outline** pane (toggled via button or `Tab` in reader mode), tree connectors/indentation, active-heading highlight, click or keyboard `Enter` jumps directly to heading |
| 14 | **In-document find** (`tui/viewer.go`): `/` enters find bar, case-insensitive line/block matching, `"query": i/N matching lines`, gutter markers (`>` current / `*` match), `n`/`N` (and `left`/`right`/`p`) cycling, `Esc` clears | Client-side over rendered document blocks | Reader find bar (`/` when reader focused, or `Cmd/Ctrl+F`), match counter (`i/N`), highlighted match runs + left gutter markers (`>`/`*`), Next/Prev buttons + `n`/`N` cycling with automatic `VList.scroll_to`, `Esc` clears |
| 15 | **Text selection & clipboard copy** (`tui/viewer_mouse.go`, `viewer_selection.go`, `clipboard.go`): drag-select text in document and copy to system clipboard + status toast | Native `ui.WindowHost.clipboard_write` | Pointer drag-selection across rendered document text via `v.on_input` with selection highlight + `Cmd/Ctrl+C` (and optional copy-on-select toggle) writing directly via `ui.WindowHost.clipboard_write` (works natively on macOS, Linux Wayland, and Linux X11), plus **Copy Ref** and **Copy Code** buttons |
| 16 | **Dark & Light theming** (`tui/palette.go`, `styles.go`): Charmtone Dark & Light palettes | N/A (client-side) | POSH Charmtone-derived Dark & Light themes in `src/ui/theme.blood`, live toggle button (`Cmd/Ctrl+Shift+T`), calls `Window.set_theme` on macOS |
| 17 | **Status notifications & help bar** (`tui/status.go`, `bottom_bar.go`): 5s auto-expiring `INFO`/`OKAY!`/`WARNING`/`ERROR` bar + contextual key hints | Bridge errors/warnings & client events | Bottom status bar showing contextual shortcut hints normally, swapping to styled `OKAY!` / `WARNING` / `ERROR` banners with 5-second `cmds.after` ID-guarded expiry |
| 18 | **Quit confirmation & clean shutdown** (`tui/root.go`, `QuitConfirmationFilter`): `Quit POSH? [y/N]`, cancels active sync, waits for pending bookmark writes before exit | `sync/cancel`, stdin EOF | `Runner.set_quit_policy(.Ask)` + `Shell.on_close`/`Shell.on_quit` routing `q`, `Cmd/Ctrl+Q`, and window close through Quit Confirmation modal (`[y/N]`), flushing pending `bookmarks/set` calls and cancelling active sync before closing `posh bridge` |

---

## 3. System Architecture

### 3.1 Process & IPC Topology

Spawning one persistent hidden Go child process (`posh bridge`) from `posh-blood` avoids re-implementing POSH's Go internals, keeps SQLite and parsed `Gemfile.lock` warm in memory for `<5 ms` live search, supports instant request cancellation (`$/cancelRequest`), and streams real-time sync progress notifications.

```mermaid
flowchart LR
    subgraph Blood["posh-blood (Blood v0.0.20 + pkg/ui)"]
        Runner["ui.app.Runner<Main, Msg>\n(GPU Window · Metal / Vulkan wgpu)"]
        State["Elm State Machine\n(Workspace · Nav · Bookmarks · Search · Sync)"]
        MD["Markdown + Ruby Syntax\n+ Inline Image Cache (pkg/md, pkg/image)"]
        Client["Bridge Client (PoolTasks)\n(Reader/Writer Tasks · Channel · Wake Pipe)"]

        Runner <--> State
        State --> MD
        State -- "Request / Cancel\nChannel<BridgeOut>" --> Client
        Client -- "Response / Notification\nChannel<BridgeIn> + Shell.fd wake" --> Runner
    end

    subgraph Go["posh bridge (Go — hidden subcommand)"]
        Dispatch["internal/bridge.Server\n(NDJSON JSON-RPC 2.0 Dispatcher\nPer-Request Cancel · Mutex Writer)"]
        Core["internal/{gemfile,storage,docsets,bookmarks,syncer,config}"]
        Dispatch --> Core
    end

    Client <== "NDJSON JSON-RPC 2.0\n(stdin / stdout pipes via std.sys.IoChild)" ==> Dispatch
```

### 3.2 Zero-Polling Async Event Loop (`std.sys.IoChild` + `PoolTasks` + `Shell.fd`)

A key Blood `v0.0.20` detail verified directly from `anomalyco/blood`:
- `std.sys.IoChild` provides full bidirectional pipes (`write_all`, `read_stdout_some`, `close_stdin`, `abort`), but keeps its internal pipe file descriptors `priv`.
- `ui.app.Runner` supports native zero-CPU-idle FD wakeups via `Shell.fd(fd, msg)` (`blood_ui_watch_fd`, implemented with GCD dispatch sources on macOS and `poll` on Linux).

To bridge these cleanly with **zero polling overhead and zero UI thread blocking**:

1. `main()` provides `{ ui.WindowHost, std.tasks.PoolTasks, std.sys.Host, ui.desktop.Host.Live }`.
2. Inside `std.tasks.scope`, `posh-blood` creates:
   - `req_ch: Channel<BridgeWireOut>` (UI → bridge writer)
   - `evt_ch: Channel<BridgeWireIn>` (bridge reader → UI)
   - A lightweight POSIX self-pipe `(wake_r, wake_w)` (non-blocking).
3. Two background tasks run inside `scope`:
   - **Writer task:** blocks on `req_ch.recv()`, writes NDJSON bytes to `IoChild` stdin (closing stdin on channel close so `posh bridge` exits gracefully).
   - **Reader task:** loops on `IoChild.read_stdout_some(...)`, splits on `\n`, parses JSON-RPC 2.0 frames using `pkg/jsonrpc`, pushes `BridgeWireIn` to `evt_ch`, and writes 1 wake byte to `wake_w`. On EOF/crash, sends `BridgeWireIn.Disconnected { exit_code, stderr }` and wakes the UI.
4. `shell(state, mut sh)` declares `sh.fd(wake_r, Msg.BridgeReadable)`. Whenever `posh bridge` emits a response or `sync/progress` notification, the OS immediately wakes `Runner`, which drains `wake_r` and all pending items from `evt_ch.try_recv()` in one frame turn!

```mermaid
sequenceDiagram
    participant UI as ui.app.Runner (Main Thread)
    participant W as Writer Task (PoolTasks)
    participant Go as posh bridge (Go)
    participant R as Reader Task (PoolTasks)

    UI->>W: req_ch.try_send(search/query id=42)
    W->>Go: write NDJSON line to stdin
    Note over UI: User types another char 30ms later
    UI->>W: req_ch.try_send($/cancelRequest id=42)
    UI->>W: req_ch.try_send(search/query id=43)
    W->>Go: write cancel(42) + query(43)
    Go-->>R: response(id=43, hits=[...])
    R->>UI: evt_ch.try_send(Response(43)) + write(wake_w, 1B)
    Note over UI: Shell.fd(wake_r) wakes Runner immediately
    UI->>UI: Drain evt_ch → update search results → GPU frame
```

### 3.3 Multi-Pane Workspace Layout

```text
┌────────────────────────────────────────────────────────────────────────────────────────┐
│ [ 📁 my-rails-app ▾ ]  [ 🔍 Search all libraries / current docset... (⌘K or /) ] [↻][☀]│
├────────────────────────┬─────────────────────────────────────────────┬─────────────────┤
│ [Docsets] [Bookmarks]  │ ← →  gem:activerecord 8.0.1 / Base.md  ★ ⎘ │ Outline      [✕]│
│ [ Filter...      (f) ] │ ─────────────────────────────────────────── │ ─────────────── │
│                        │  [/ find in document...    2/7  ↑ ↓  ✕ ]    │ ActiveRecord…   │
│ ▸ api   ruby    3.4.5  │                                             │ ├── Overview    │
│ ▾ api   activerecord   │  # ActiveRecord::Base                       │ ├── Class Meth… │
│   [Classes|Methods|    │                                             │ │   ├── find    │
│    Files]              │  Active Record objects don't specify their  │ │   ╰── where   │
│   • ActiveRecord       │  attributes directly, but rather infer them │ ╰── Instance …  │
│   ▸ Base               │  from the table definition...               │     ├── save    │
│   • Relation           │                                             │     ╰── destroy │
│   • Migration          │  ┌─ ruby ────────────────────────── [Copy]┐ │                 │
│ ▸ guide rails   8.0.1  │  │ class Product < ApplicationRecord      │ │                 │
│ ▸ api   sidekiq 7.3.0  │  │   validates :name, presence: true      │ │                 │
│                        │  │ end                                    │ │                 │
│                        │  └────────────────────────────────────────┘ │                 │
│                        │  [ Inline Docset Image (PNG/JPEG/WebP) ]    │                 │
├────────────────────────┴─────────────────────────────────────────────┴─────────────────┤
│ OKAY! Added to bookmarks   │   j/k move · f filter · / search · b bookmark · Tab pane │
└────────────────────────────────────────────────────────────────────────────────────────┘
```

- **Resizable splitters:** Vertical drag handles (`v.on_drag`) between Left Sidebar ↔ Center Reader (default `260 pt`, clamped `[180, 440]`) and Center Reader ↔ Right Outline (default `230 pt`, clamped `[160, 380]`).
- **Pane focus & keyboard parity:** Focus rings clearly indicate the active pane (`Sidebar`, `Reader`, `Outline`, `Search`). Every TUI shortcut works seamlessly:
  - In **Sidebar**: `j`/`k`/`↓`/`↑` navigate, `Enter` opens docset or document, `Backspace`/`Esc` steps back from docset contents to docsets list, `Tab`/`Shift+Tab` switches `Docsets`/`Bookmarks` or `Classes`/`Methods`/`Files`, `f` focuses filter, `b` toggles bookmark (or `b`/`x` prompts removal in Bookmarks tab), `/` opens search (scoped when inside a docset, global at project root).
  - In **Reader**: `j`/`k`/`↓`/`↑`/`Space`/`PgDn`/`PgUp` scroll, `/` or `Cmd/Ctrl+F` opens in-doc find, `n`/`N` (and `left`/`right`/`p` when find active) cycle matches, `b` toggles bookmark, `Tab` focuses/toggles Outline, `Backspace` pops 1 document back, `Esc` clears active find first then collapses document stack back to originating view.
  - In **Global / Any non-input focus**: `Cmd/Ctrl+K` opens global search, `Cmd/Ctrl+Shift+T` toggles Dark/Light theme, `Cmd/Ctrl+R` triggers sync, `q` / `Cmd/Ctrl+Q` / window close triggers quit confirmation.
  - **Input-safe shortcut handling:** Remember Blood `pkg/ui`'s verified rule: `v.key` runs *before* a focused text field's own editing! Therefore, single-letter shortcuts (`j`, `k`, `f`, `b`, `/`, `q`, `n`, `N`, `x`) are **only registered when no text input is focused**, while `Esc`, `Enter`, `Down`, `Ctrl+J`, and `Cmd/Ctrl+*` shortcuts remain active inside text inputs as appropriate.

---

## 4. Bridge Protocol Specification (`posh bridge`)

### 4.1 Transport & Framing

- **Invocation:** `posh bridge` (hidden Cobra subcommand; optionally accepts `--host URL` inherited from global flags if present, and reads `POSH` XDG directories normally).
- **Framing:** **NDJSON** — one UTF-8 JSON-RPC 2.0 object per line (`\n`-terminated) on `stdin` (client → server) and `stdout` (server → client). Diagnostics/panics go strictly to `stderr`; `stdout` is exclusively protocol frames.
- **Concurrency:**
  - The server reads requests sequentially on stdin and dispatches each request on its own goroutine with a cancellable `context.Context` tracked by request `id`.
  - All writes to `stdout` are serialized through a `sync.Mutex` (`bufio.Writer` + `Flush()` per frame).
  - `$/cancelRequest` (notification with `params: { "id": <id> }`) immediately cancels the matching request's `context.Context`.
  - Closing `stdin` (EOF) cancels all in-flight contexts (including any active sync), waits for workers to exit cleanly, closes `*posh.Storage`, and exits with code `0`.

### 4.2 Standard Error Codes

| Code | Name | Meaning |
|---|---|---|
| `-32700` | Parse error | Malformed JSON line |
| `-32600` | Invalid request | Missing `jsonrpc: "2.0"` or `method` |
| `-32601` | Method not found | Unknown RPC method |
| `-32602` | Invalid params | Missing/invalid parameter fields |
| `-32603` | Internal error | Unexpected storage/IO failure |
| `-32800` | Request cancelled | Request cancelled via `$/cancelRequest` or shutdown |
| `-32001` | Project not found | Directory missing, not a directory, or no `Gemfile.lock` (`data.hint` carries recovery message matching `cmd/root.go`) |
| `-32002` | Document not found | Requested docset or Markdown document does not exist |
| `-32003` | Anchor not found | Requested `#fragment` does not exist in document |
| `-32004` | Image unavailable | Image missing, outside docset root, unsupported format, or exceeds 10 MiB / 16 MP limit |
| `-32005` | Sync already running | A sync operation is already in progress on this bridge session |
| `-32006` | Bookmark error | Invalid bookmark entry or `.posh/bookmarks` IO failure |

### 4.3 RPC Methods & Notifications

#### 1. `bridge/hello`
Handshakes protocol version and exposes POSH build/environment metadata.
- **Request:** `{}`
- **Response:**
  ```json
  {
    "protocol_version": 1,
    "posh_version": "0.14.0",
    "docsets_host": "https://trove.poshtui.com",
    "capabilities": {
      "sync": true,
      "images": true,
      "bookmarks": true,
      "cancel": true
    }
  }
  ```

#### 2. `project/open`
Resolves a Ruby project directory (`Gemfile.lock` + `.ruby-version`/`ruby --version`), caches the parsed `g.Gemfile` keyed by canonical `project_dir` (auto-reloading whenever `Gemfile.lock` mtime/size changes), and returns installed docsets in exact `tui/gemfile.go` order.
- **Request:** `{ "path": "/abs/path/or/empty-for-cwd" }`
- **Response:**
  ```json
  {
    "project_dir": "/abs/path/to/app",
    "project_name": "my-rails-app",
    "ruby_version": "3.4.5",
    "total_libraries": 42,
    "docsets": [
      {
        "library_type": "gem",
        "library_name": "activerecord",
        "version": "8.0.1",
        "kind": "api",
        "display_kind": "api",
        "docset_path": "/gems/activerecord/8.0.1/api",
        "is_guide": false
      }
    ],
    "git_libraries": [
      { "name": "private_gem", "version": "0.1.0", "remote": "https://github.com/org/private_gem", "revision": "abc123..." }
    ],
    "has_installed_docs": true,
    "prompt_sync": false
  }
  ```
  - `prompt_sync` mirrors `tui/gemfile.go`: `len(docsets) == 0 && total_libraries > 0`.

#### 3. `docset/contents`
Returns the exact TUI-categorized contents of an installed docset (`tui/docsets.go`: excludes `Constant` and `Attribute`, formats `::method` vs `#method` with owner subtitle, sorts methods ignoring `#`/`::`, collapses guides to `files` only).
- **Request:**
  ```json
  {
    "project_dir": "/abs/path/to/app",
    "library_type": "gem",
    "library_name": "activerecord",
    "version": "8.0.1",
    "kind": "api"
  }
  ```
- **Response:**
  ```json
  {
    "docset": {
      "library_type": "gem",
      "library_name": "activerecord",
      "version": "8.0.1",
      "kind": "api",
      "is_guide": false
    },
    "sections": [
      {
        "id": "classes",
        "label": "classes",
        "items": [
          {
            "title": "ActiveRecord::Base",
            "subtitle": "Class",
            "name": "ActiveRecord::Base",
            "type": "Class",
            "path": "ActiveRecord/Base.md",
            "filter_value": "ActiveRecord::Base"
          }
        ]
      },
      {
        "id": "methods",
        "label": "methods",
        "items": [
          {
            "title": "::where",
            "subtitle": "ActiveRecord::QueryMethods",
            "name": "ActiveRecord::QueryMethods.where",
            "type": "Method",
            "path": "ActiveRecord/QueryMethods.md#method-c-where",
            "filter_value": "ActiveRecord::QueryMethods.where"
          }
        ]
      },
      {
        "id": "files",
        "label": "files",
        "items": []
      }
    ]
  }
  ```
  - Only non-empty sections are returned (matching `slices.DeleteFunc` in `tui/docsets.go`).

#### 4. `search/query`
Executes `Storage.SearchContentScopes` across either all installed project docsets (when `scope` is omitted) or one specific docset, supporting cancellation via `$/cancelRequest`.
- **Request:**
  ```json
  {
    "project_dir": "/abs/path/to/app",
    "query": "has_many through",
    "scope": {
      "library_type": "gem",
      "library_name": "activerecord",
      "version": "8.0.1",
      "kind": "api"
    },
    "limit": 200,
    "offset": 0
  }
  ```
  (`scope` is optional; `limit` defaults to `200`, capped at `200`; `offset` defaults to `0`.)
- **Response:**
  ```json
  {
    "scope_title": "Search all libraries",
    "results": [
      {
        "name": "ActiveRecord::Associations::ClassMethods#has_many",
        "type": "Method",
        "path": "ActiveRecord/Associations/ClassMethods.md#method-i-has_many",
        "library_type": "gem",
        "library_name": "activerecord",
        "version": "8.0.1",
        "docset_kind": "api",
        "snippet": "Specifies a one-to-many association. The following methods...",
        "snippet_matches": [{ "start": 12, "end": 23 }],
        "preview": "Specifies a one-to-many association...",
        "preview_matches": [{ "start": 12, "end": 23 }],
        "start_line": 42,
        "end_line": 58
      }
    ],
    "incomplete_index": false,
    "warning": ""
  }
  ```
  - Including pre-normalized `preview` + `preview_matches` (applying the exact RDoc heading-strip + Goldmark inline text extraction from `tui/search.go:searchPreview`) guarantees identical snippet highlights to the TUI!

#### 5. `document/open`
Reads a rooted Markdown document via `d.ReadDocumentFromRoot`, runs `d.AnalyzeMarkdown` + `d.OutlineBranches`, collects validated local image destinations, and resolves bookmark status.
- **Request:**
  ```json
  {
    "project_dir": "/abs/path/to/app",
    "library_type": "gem",
    "library_name": "activerecord",
    "version": "8.0.1",
    "kind": "api",
    "path": "ActiveRecord/Base.md",
    "fragment": "method-c-find"
  }
  ```
  (If `path` contains `#fragment`, the bridge splits it cleanly just like `tui/document_refs.go`.)
- **Response:**
  ```json
  {
    "ref": "gem:activerecord/api/ActiveRecord/Base.md",
    "library_type": "gem",
    "library_name": "activerecord",
    "version": "8.0.1",
    "docset_kind": "api",
    "relative_path": "ActiveRecord/Base.md",
    "title": "ActiveRecord::Base",
    "fragment": "method-c-find",
    "markdown": "# ActiveRecord::Base\n...",
    "has_outline": true,
    "headings": [
      { "id": "activerecord-base", "title": "ActiveRecord::Base", "level": 1, "depth": 0, "branch": "", "source_line": 0 },
      { "id": "method-c-find", "title": "find", "level": 3, "depth": 1, "branch": "├──", "source_line": 128 }
    ],
    "targets": [
      { "ids": ["method-c-find", "find"], "source_line": 128, "heading_index": 1 }
    ],
    "images": [
      { "destination": "images/diagram.png", "width": 800, "height": 420 }
    ],
    "bookmark": {
      "enabled": true,
      "bookmarked": false,
      "error": ""
    }
  }
  ```
  - Returning `targets` (all alias IDs + `source_line` + `heading_index`, including `<a id="...">` HTML anchors) ensures 100% parity with `internal/docsets/markdown_section.go` and `tui/viewer_outline.go`!

#### 6. `document/resolve_link`
Classifies and resolves any clicked Markdown link destination using `d.Document.OpenLink` and `webLinkURL` rules (`http`/`https` with non-empty host only).
- **Request:**
  ```json
  {
    "project_dir": "/abs/path/to/app",
    "library_type": "gem",
    "library_name": "activerecord",
    "version": "8.0.1",
    "kind": "api",
    "current_path": "ActiveRecord/Base.md",
    "destination": "Relation.md#method-i-where"
  }
  ```
- **Response:**
  ```json
  {
    "kind": "document",
    "target_path": "ActiveRecord/Relation.md",
    "fragment": "method-i-where",
    "url": ""
  }
  ```
  `kind` is one of `"same_document"`, `"document"`, `"external"`, or `"unsupported"`.

#### 7. `document/read_image`
Safely reads and validates a local image referenced by a document inside its docset root (enforcing `internal/docsets/images.go`'s 10 MiB and 16 MP limits and path-containment rules), returning base64-encoded original image bytes (PNG/JPEG/GIF/WebP) + decoded dimensions so `posh-blood` decodes natively with `pkg/image` and uploads to the GPU.
- **Request:**
  ```json
  {
    "project_dir": "/abs/path/to/app",
    "library_type": "gem",
    "library_name": "rails",
    "version": "8.0.1",
    "kind": "guide",
    "current_path": "active_record_basics.md",
    "destination": "images/erd.png"
  }
  ```
- **Response:**
  ```json
  {
    "key": "images/erd.png",
    "format": "png",
    "width": 800,
    "height": 420,
    "data_base64": "iVBORw0KGgo..."
  }
  ```

#### 8. `bookmarks/list`
Loads `.posh/bookmarks` and resolves each entry against the project's `Gemfile.lock` and local docset storage (mirroring `tui/gemfile_bookmarks.go:listBookmarkItems`).
- **Request:** `{ "project_dir": "/abs/path/to/app" }`
- **Response:**
  ```json
  {
    "items": [
      {
        "library_type": "gem",
        "library_name": "activerecord",
        "version": "8.0.1",
        "docset_kind": "api",
        "document_path": "ActiveRecord/Base.md",
        "title": "ActiveRecord::Base",
        "status": "available",
        "error": ""
      }
    ]
  }
  ```
  `status` is `"available"`, `"missing_from_gemfile"`, `"unavailable"`, or `"error"`.

#### 9. `bookmarks/set`
Atomically adds or removes a bookmark in `.posh/bookmarks` via `bookmarks.Set` (preserving file locks and `.posh/.gitignore` creation).
- **Request:**
  ```json
  {
    "project_dir": "/abs/path/to/app",
    "library_type": "gem",
    "library_name": "activerecord",
    "docset_kind": "api",
    "document_path": "ActiveRecord/Base.md",
    "bookmarked": true
  }
  ```
- **Response:** `{ "bookmarked": true }`

#### 10. `sync/start`, `sync/cancel`, and Streaming Notifications
Runs `syncer.Run` for the project's `Gemfile.SyncLibraries()` in a cancellable background goroutine.
- **Request (`sync/start`):** `{ "project_dir": "/abs/path/to/app" }`
- **Response (`sync/start`):** `{ "sync_id": 1 }` (returns immediately once started)
- **Server Notification (`sync/progress`):**
  ```json
  {
    "jsonrpc": "2.0",
    "method": "sync/progress",
    "params": {
      "sync_id": 1,
      "stage": 1,
      "stage_name": "download",
      "title": "Download [3/12]: activerecord 8.0.1",
      "done": false,
      "stages": [
        { "id": "check", "title": "Coverage: 12/12 documented...", "active": false, "done": true },
        { "id": "download", "title": "Download [3/12]: activerecord 8.0.1", "active": true, "done": false },
        { "id": "import", "title": "Import", "active": false, "done": false }
      ]
    }
  }
  ```
- **Server Notification (`sync/finished`):**
  ```json
  {
    "jsonrpc": "2.0",
    "method": "sync/finished",
    "params": {
      "sync_id": 1,
      "cancelled": false,
      "coverage": { "total": 12, "covered": 12, "local": 4, "to_sync": 8, "unavailable": 0 },
      "unavailable_libraries": [],
      "warning": "",
      "error": ""
    }
  }
  ```
- **Request (`sync/cancel`):** `{ "sync_id": 1 }` → Response: `{ "cancelled": true }`

---

## 5. Proposed Changes — Go Side (`skatkov/posh`)

All Go additions strictly follow `/home/sk/Code/posh/AGENTS.md`:
- **100.0% statement coverage** across `./cmd`, `./internal/...`, `./tui`
- **100% mutation coverage** on `GOOZE_DIFF=origin/main mise run gooze`
- Zero `golangci-lint` issues
- **Zero changes** to existing CLI help text, flags, or MCP descriptions (`posh bridge` uses `Hidden: true`)

### Files in `/home/sk/Code/posh`

| Action | File | Responsibility |
|---|---|---|
| `[NEW]` | `internal/bridge/protocol.go` | JSON-RPC 2.0 envelopes (`Request`, `Response`, `RPCError`, `Notification`), error constructors, and typed parameter/result structs for all 10 RPC methods |
| `[NEW]` | `internal/bridge/server.go` | `Server` managing `*posh.Storage`, `Gemfile` cache (stat-invalidated on `Gemfile.lock` mtime/size change), NDJSON reader loop, serialized stdout writer, per-request `context.CancelFunc` registry (`$/cancelRequest`), and graceful EOF shutdown |
| `[NEW]` | `internal/bridge/handlers.go` | Handlers for `bridge/hello`, `project/open`, `docset/contents`, `search/query` (including RDoc snippet preview extraction), `document/open`, `document/resolve_link`, `document/read_image`, `bookmarks/list`, and `bookmarks/set` |
| `[NEW]` | `internal/bridge/sync.go` | Active sync coordinator (`sync/start`, `sync/cancel`), `syncer.Stages` tracking, `sync/progress` and `sync/finished` notification emission, shutdown cancellation wait |
| `[NEW]` | `internal/bridge/server_test.go` | Comprehensive behavioral tests covering every RPC method, error code, cancellation, `Gemfile.lock` reload, `#method-c-` vs `#method-i-` formatting, guides vs API, snippet preview matching, image size/escape validation, bookmarks round-trip, streaming sync progress/cancel/error/warning, and EOF cleanup |
| `[NEW]` | `cmd/bridge.go` | Hidden Cobra subcommand `posh bridge` (`Hidden: true`, `Args: commandNoArgs`) opening storage and invoking `bridge.Serve(cmd.Context(), storage, os.Stdin, os.Stdout)` |
| `[NEW]` | `cmd/bridge_test.go` | Command wiring tests verifying hidden flag, no-args enforcement, storage error handling, and EOF exit 0 |

### Shared Helper Extraction Note
Where `tui/` currently holds pure presentation-adjacent domain logic that `internal/bridge` also needs—specifically:
- `docset` sectioning & `memberName` (`#method-c-` → `::` vs `#`) from `tui/docsets.go`
- RDoc snippet preview extraction (`searchPreviewHeading` + Goldmark inline walk) from `tui/search.go`
- `webLinkURL` (`http`/`https` host check) from `tui/browser.go`
- Safe image bytes reading (`ReadImageBytes` alongside `ReadImage` in `internal/docsets/images.go`)

We will extract small, focused helpers in `internal/docsets` (or share cleanly without circular imports) so **TUI and Bridge can never drift** in behavior!

### Website Documentation Follow-up (Requires Explicit User Approval Later)
Per `AGENTS.md`, we will **not** modify `website/` during implementation without explicit user approval. Once `posh-blood` is ready to announce, we can propose adding a desktop GUI section/link in `website/docs/usage.md` and `website/index.html`.

---

## 6. Proposed Changes — Blood GUI Repository (`../posh-blood`)

### 6.1 Repository Layout

```text
posh-blood/
├── LICENSE                       # MIT License (matching posh & blood)
├── README.md                     # Build, prerequisites (macOS & Linux), usage, shortcuts
├── PLAN.md                       # This architecture & implementation plan
├── package.blood                 # Blood package manifest (toolchain pin, deps, caps, grants)
├── package.lock                  # Reproducible Blood dependency lockfile
├── blood-lint.json               # {"lexicon": true}
├── .gitignore                    # .blood/, target/, dist/, *.png test outputs
├── scripts/
│   └── wgpu-cc.sh                # Helper Clang wrapper for Linux wgpu-native v29 installs
├── src/
│   ├── main.blood                # CLI arg parsing, Runner loop, Shell.fd wake, QuitPolicy.Ask
│   ├── bridge/
│   │   ├── service.blood         # `service Bridge` effect + `BridgeLive` + `BridgeMock`
│   │   ├── protocol.blood        # @derive(std.Json) DTOs + pkg/jsonrpc encode/decode
│   │   └── process.blood         # `posh` binary discovery, std.sys.IoChild, PoolTasks reader/writer, self-pipe wake
│   ├── state/
│   │   ├── app.blood             # Root AppState, Msg enum, pure Elm `on(mut s, move msg, mut cmds)`
│   │   ├── navigation.blood      # Navigation stack + Back/Forward history (Backspace pop vs Esc collapse)
│   │   ├── bookmarks.blood       # Queued per-entry bookmark session + quit-flush guard
│   │   ├── search.blood          # Global & docset-scoped live search, 75ms debounce, $/cancelRequest
│   │   ├── sync.blood            # 3-stage sync state, empty-state prompt, manual refresh, cancel
│   │   └── status.blood          # 5s TTL status banner state (Info/Success/Warn/Error)
│   ├── markdown/
│   │   ├── model.blood           # Rich block/inline IR (Headings, Paragraphs, Code, Lists, Tables, Images, Anchors)
│   │   ├── parser.blood          # pkg/md EventStream + bridge headings/targets -> DocumentIR
│   │   ├── ruby_syntax.blood     # Pure-Blood Ruby/ERB/Gemfile syntax lexer (matching pkg/syntax.Tone)
│   │   ├── layout.blood          # Width-aware inline flow wrap (View.measure_text) + VList heights & anchor offsets
│   │   ├── find.blood            # In-document case-insensitive find, match spans, n/N wrap-around
│   │   └── selection.blood       # Pointer hit-test & drag text selection + plain-text extraction
│   ├── images/
│   │   └── cache.blood           # Base64 decode -> pkg/image.decode -> Window.upload_image / release_image LRU
│   ├── platform/
│   │   └── desktop.blood         # Clipboard (WindowHost.clipboard_write), external URL opener, folder picker
│   └── ui/
│       ├── theme.blood           # POSH Charmtone Dark & Light themes, typography, spacing tokens
│       ├── workspace.blood       # Top toolbar, resizable 3-pane split layout, bottom status/help bar
│       ├── sidebar.blood         # Docsets/Bookmarks tabs, pkg/fuzzy filter, Classes/Methods/Files drill-down
│       ├── reader.blood          # Document header, find bar, VList Markdown blocks, code copy, links, images
│       ├── outline.blood         # Collapsible right heading tree with OutlineBranches & click/Enter jump
│       ├── search_panel.blood    # Global & scoped search results panel with highlighted title & snippet runs
│       ├── modals.blood          # Sync progress modal, Remove Bookmark dialog, Quit dialog, Project Picker modal
│       └── keymap.blood          # Input-safe Vim + Arrow + Cmd/Ctrl unified keyboard bindings
└── tests/
    ├── bridge_protocol_tests.blood
    ├── state_navigation_tests.blood
    ├── state_bookmarks_tests.blood
    ├── state_search_tests.blood
    ├── state_sync_tests.blood
    ├── markdown_parser_tests.blood
    ├── ruby_syntax_tests.blood
    ├── markdown_find_selection_tests.blood
    ├── ui_headless_tests.blood   # Full FakeShell + OutlineText UI interaction tests
    └── e2e_bridge_tests.blood    # Live integration test spawning compiled `posh bridge` on testdata/
```

### 6.2 Blood Package Manifest (`package.blood`)

```blood
Package {
    name: "posh_blood"
    entry: "posh_blood.main"
    toolchain: "0.0.20"
    deps: [
        Dep { name: "ui", source: .Blood, allow_ffi: true, allow_callbacks: ["blood_ui_live_relayout_cb"] }
        Dep { name: "ui.app", source: .Blood, allow_ffi: true }
        Dep { name: "ui.desktop", source: .Blood, allow_ffi: true }
        Dep { name: "jsonrpc", source: .Blood }
        Dep { name: "md", source: .Blood }
        Dep { name: "image", source: .Blood }
        Dep { name: "fuzzy", source: .Blood }
        Dep { name: "syntax", source: .Blood }
        Dep { name: "color", source: .Blood }
    ]
}
```
*(Exact transitive `grants` and `caps` will be generated and locked with `blood pkg add` and `blood pkg lock` once Blood is installed locally.)*

### 6.3 Core Blood Technical Designs

#### A. Effect-Abstracted Bridge (`src/bridge/service.blood`)
Using Blood's typed effects cleanly decouples UI logic from OS processes so tests run instantaneously without spawning subprocesses:

```blood
namespace posh_blood.bridge

pub service Bridge {
    fn send_request(id: u64, method: str, params_json: str) fails { BridgeError }
    fn send_cancel(target_id: u64) fails { BridgeError }
    fn drain_events(mut out: Vec<BridgeEvent>)
    fn wake_fd() -> Option<i32>
    fn shutdown()
}
```

- **`BridgeLive`:** Wraps `std.sys.IoChild` (`posh bridge`) + `PoolTasks` writer/reader tasks + `Channel<BridgeWireOut>`/`Channel<BridgeWireIn>` + non-blocking wake pipe.
- **`BridgeMock`:** Pure in-memory queue for deterministic unit & headless UI tests (`ui.FakeShell` + `ui.OutlineText`).

#### B. Binary Discovery Order (`src/bridge/process.blood`)
1. Explicit `--posh-bin PATH` CLI flag
2. `$POSH_BIN` environment variable (`std.sys.Env.var("POSH_BIN")`)
3. Sibling `posh` executable next to `posh-blood` (for bundled app releases)
4. `std.sys.which("posh", .Executable)` on `$PATH`
5. Clear in-app actionable error screen if `posh` is not found (with install instructions).

#### C. Markdown Rendering, Wrapping, Anchors & Selection (`src/markdown/`)
Verified from `pkg/ui`: `v.text` supports single-style wrapped text, and `ui.VList` provides a Fenwick-tree virtual list with exact `VList.scroll_to(ui.engine.units(y_pt))`.

To achieve full rich Markdown + inline links + inline code + search highlights + drag selection + anchor scrolling:
1. **Parse once per document:** `md.parse_events(markdown, .Gfm, ...)` produces structured blocks (`Heading`, `Paragraph`, `CodeBlock`, `ListItem`, `Blockquote`, `Table`, `DefinitionItem`, `Rule`, `ImageBlock`).
2. **Anchor mapping:** Bridge `document/open` returns exact `targets` (`ids`, `source_line`, `heading_index`) computed by Go's `d.AnalyzeMarkdown`. Each parsed block records its source line range so every heading ID and `<a id="...">` HTML anchor maps deterministically to a `block_index`!
3. **Width-aware inline layout:** Whenever document content or reader width changes, `layout.blood` measures inline runs with `View.measure_text` and packs wrapped visual lines per block (plain text, bold, italic, strikethrough, inline code pills, clickable link runs, search-match highlight runs).
4. **Syntax highlighting (`ruby_syntax.blood` + `pkg/syntax`):**
   - Because `pkg/syntax` (`v0.0.20`) ships 10 languages (`Blood`, `Rust`, `WebScript`, `Python`, `Shell`, `Json`, `C`, `Sql`, `Diff`, `Plain`) and does **not** yet include Ruby, `posh-blood` implements a zero-C, zero-alloc **Ruby / ERB / Gemfile** line lexer emitting `syntax.Span` (`Keyword`, `StringLit`, `Comment`, `Number`, `Type` for constants, `Function` for `def` names, `Constant` for `:symbols`, `Property` for `@ivar`/`@@cvar`, `Variable` for `$global`, `Operator`, `Punctuation`).
   - Non-Ruby fenced blocks (`sh`/`bash`, `json`, `sql`, `js`/`ts`, `html`/`erb`, `diff`, `c`, `rust`, `python`, `blood`) delegate directly to `pkg/syntax`.
5. **Exact programmatic scroll:** `VList` tracks each block's height in 1/64-point units (`ui.engine.units(h_pt)`). Jumping to an outline heading, `#fragment` link, or `n`/`N` in-doc find match computes the target block's prefix-sum Y offset and calls `vlist.scroll_to(y_units)`.
6. **Text selection & copy:** The reader wraps its visible block area with `v.on_input` tracking pointer `Down` → `Move` → `Up` against laid-out visual lines/character x-offsets, paints a Charmtone selection overlay rectangle behind selected spans, and copies the exact plain text via `ui.WindowHost.clipboard_write` on `Cmd/Ctrl+C` (or Copy action, matching TUI drag-to-copy ergonomics).

#### D. Inline Images (`src/images/cache.blood`)
1. `document/open` returns the validated `images` manifest (`destination`, `width`, `height`) so the layout immediately reserves exact aspect-ratio placeholder boxes without layout shift!
2. `posh-blood` fetches images lazily (prioritizing visible viewport images first) via `document/read_image`.
3. Base64 bytes are decoded in pure Blood (`std.enc.base64`), rasterized to straight RGBA8 with `pkg/image.decode(bytes, Caps.default())`, and uploaded via `r.with_window(MAIN) { mut sh => sh.upload_image(rgba, w, h) }`.
4. Switching documents releases textures exceeding the LRU budget via `sh.release_image(id)`.

#### E. Cross-Platform Desktop Services (`src/platform/desktop.blood`)
| Capability | macOS | Linux (Wayland / X11) |
|---|---|---|
| **Text clipboard copy** | `ui.WindowHost.clipboard_write` (native AppKit) | `ui.WindowHost.clipboard_write` (native Wayland / XCB) |
| **Open external `http`/`https` URL** | `ui.desktop.open_url(url)` | Strict `http://`/`https://` validation + `std.sys.spawn` `xdg-open` (detached, no shell) |
| **Open project folder** | `ui.desktop.open_files(can_choose_directories: true)` | Built-in Blood folder picker modal (path input + directory listing via `std.sys.Fs.list` + recent projects list) |
| **Window theme sync** | `Window.set_theme(.Dark \| .Light)` + app palette | App palette (Linux host currently stubs native window-bar theme; all in-window surfaces switch live) |

---

## 7. Known Blood `v0.0.20` Constraints & Concrete Mitigations

Every constraint below was verified directly against `anomalyco/blood` (`dev` / `v0.0.20`):

| Verified Blood Constraint | Impact | Concrete Mitigation in `posh-blood` |
|---|---|---|
| `pkg/syntax` lacks Ruby | Ruby docs are POSH's primary content | Dedicated zero-alloc `src/markdown/ruby_syntax.blood` lexer emitting `syntax.Tone` spans + full test suite |
| `ui.desktop` returns `Unsupported` on Linux (`desktop_stub.c`) | No native Linux folder dialog or `open_url` via `ui.desktop` | `src/platform/desktop.blood` uses `ui.desktop` on macOS and falls back to `xdg-open` (URL) + native Blood folder browser modal (project picker) on Linux |
| `v.key` runs *before* focused text fields & Tab/Enter | Single-key shortcuts (`j`, `k`, `f`, `b`, `/`, `q`) would hijack typing | Register bare-key `v.key` shortcuts ONLY when `state.active_text_input == .None`; keep `Cmd/Ctrl+*` and `Esc` active where intended |
| `ui.StyleId` is frame-scoped (1 frame lifetime) | Caching `StyleId` across frames corrupts styles | Store `ui.Style` structs in `ThemePalette`, intern once per `draw` pass via `v.style(...)` |
| `v.on_click` is a no-op on `Scroll` and `Field` nodes | Clicking scroll container won't focus/dismiss | Attach `v.on_click` to child rows/buttons/link runs; use `v.on_input` on non-scroll reader container for drag selection |
| Only left mouse button is delivered on desktop | No native right-click context menus | Expose all actions via left-click buttons/icons + toolbar + keyboard shortcuts (`b`, copy ref, copy code, remove) |
| Linux `wgpu-native` v29 defaults to 128 MiB GPU allocation | High idle VRAM on Linux if using stock prebuilt `wgpu-native` | Document both standard `wgpu-cc` setup and Blood's documented `MemoryHints::MemoryUsage` source build (drops initial pool to 8 MiB) |
| Blood is pre-alpha (`0.x`, breaking syntax/stdlib possible) | Compiler upgrades may require updates | Pin `toolchain: "0.0.20"` in `package.blood` and commit `package.lock` for reproducible builds |

---

## 8. Prerequisites & Local Toolchain Setup

### Go (`skatkov/posh`)
- Go 1.26+ (managed by `mise.toml`), `golangci-lint`, and `gooze`.

### Blood (`../posh-blood`)
1. **Install Blood `v0.0.20`:**
   ```sh
   curl -fsSLO https://github.com/anomalyco/blood/raw/HEAD/tools/install/install.sh
   sh install.sh
   export PATH="$HOME/.blood/bin:$PATH"
   blood --version
   ```
2. **macOS (arm64, macOS 15+):**
   - Xcode Command Line Tools 16.3+ (native Metal renderer).
3. **Linux (x86-64-v3 or arm64):**
   - Clang 19+, Vulkan driver, `wgpu-native` v29 (e.g. unpacked to `~/.local/wgpu-native`), and dev headers for Wayland, XCB, `xkbcommon`, FreeType, HarfBuzz, and Fontconfig:
     ```sh
     # Fedora example:
     sudo dnf install -y clang vulkan-loader-devel wayland-devel libxcb-devel \
       libxkbcommon-devel freetype-devel harfbuzz-devel fontconfig-devel
     ```
   - Point `BLOOD_CC` at `scripts/wgpu-cc.sh` (wrapping `clang -DUI_LINUX_HAS_WGPU=1 -I"$prefix/include" -L"$prefix/lib" -Wl,-rpath,"$prefix/lib" "$@"`).
   - *(Note: Headless `blood test` works on Linux even before installing `wgpu-native`.)*

---

## 9. Phased Implementation Roadmap

Each phase produces an independently verifiable, green build and test suite.

### Phase 0: Repository Bootstrap & Toolchain Smoke Test
- Initialize `../posh-blood` Git repo, MIT `LICENSE`, `README.md`, `package.blood`, `blood-lint.json`, `scripts/wgpu-cc.sh`, `.gitignore`.
- Verify `blood check`, `blood test`, and opening a minimal `ui.app.Runner` window (plus `--headless-render` PNG check).
- **Exit criteria:** `blood check && blood test && blood lint` green; window renders locally.

### Phase 1: Go `posh bridge` (`internal/bridge` + `cmd/bridge.go`)
- Extract shared helpers (docset categorization, RDoc snippet preview extraction, web link validator, safe raw image bytes reader) so TUI and bridge share one implementation.
- Implement `internal/bridge/{protocol,server,handlers,sync}.go` covering all 10 RPC methods, `$/cancelRequest`, `Gemfile.lock` auto-reload, and streaming `sync/progress` + `sync/finished` notifications.
- Register hidden `cmd/bridge.go` (`Hidden: true`, `Args: commandNoArgs`).
- Write behavioral tests in `internal/bridge/server_test.go` and `cmd/bridge_test.go`.
- **Exit criteria:** `go test ./...`, **100.0% statement coverage** on `./cmd ./internal/... ./tui`, **100% Gooze mutation coverage** (`GOOZE_DIFF=origin/main`), and `golangci-lint run` green.

### Phase 2: Blood Bridge Client & Core State Machines
- Implement `src/bridge/{protocol,service,process}.blood` (`std.sys.IoChild` + `PoolTasks` reader/writer + `Channel` + self-pipe wake + `BridgeMock`).
- Implement pure Blood state reducers (`src/state/{app,navigation,bookmarks,search,sync,status}.blood`) with 100% unit test coverage using `BridgeMock`.
- Add live E2E test (`tests/e2e_bridge_tests.blood`) spawning compiled `posh bridge` against `../posh/testdata`.
- **Exit criteria:** All protocol, navigation, bookmark-queue, debounced-search cancellation, sync state, and E2E bridge tests pass.

### Phase 3: Multi-Pane Workspace Shell, Sidebar & Live Search UI
- Implement Charmtone Dark & Light themes (`src/ui/theme.blood`) and typography (`Runner.set_fonts`).
- Build resizable 3-pane `workspace.blood` (top toolbar, left sidebar, center pane placeholder, collapsible right outline, bottom status/help bar).
- Build `sidebar.blood`: Docsets & Bookmarks tabs, instant `pkg/fuzzy` filtering with match highlights, Classes / Methods / Files drill-down (and single-section guide view), empty states, and first-run sync prompt.
- Build `search_panel.blood`: live 75ms-debounced global & docset-scoped search with `$/cancelRequest`, highlighted titles, metadata, RDoc snippet previews, `ErrSearchIndexIncomplete` banner, and bookmark-on-result (`b`).
- **Exit criteria:** Can browse any local Ruby project, filter gems/classes/methods/files, search globally & scoped, and toggle/remove bookmarks via real `posh bridge`.

### Phase 4: Rich Markdown Reader, Ruby Highlighter, Outline & Link Navigation
- Build `src/markdown/{model,parser,ruby_syntax,layout}.blood` using `pkg/md` + `pkg/syntax` + custom Ruby/ERB/Gemfile lexer.
- Build `src/ui/reader.blood` over `ui.VList`: headings, paragraphs with inline bold/italic/code/links, syntax-highlighted fenced code blocks with Copy buttons, blockquotes, lists/task lists, tables, definition lists, rules.
- Build `src/ui/outline.blood` collapsible heading tree with `OutlineBranches`, click/`Enter` jump, and active-heading sync.
- Wire `document/resolve_link`: same-document `#fragment` & `<a id="...">` jumps via `VList.scroll_to`, relative `.md` navigation stack (Back/Forward, `Backspace` pop, `Esc` collapse), external `http`/`https` browser launch via `src/platform/desktop.blood`.
- **Exit criteria:** Full TUI-parity reading, Ruby code highlighting, outline navigation, and cross-document/external linking verified both headlessly and interactively.

### Phase 5: Inline Images, In-Document Find, Text Selection & In-App Sync Modal
- Implement `src/images/cache.blood`: lazy `document/read_image` fetch, `pkg/image.decode` → `Window.upload_image` → inline `v.image` rendering with LRU `Window.release_image` eviction.
- Implement `src/markdown/find.blood` + reader find bar (`/` or `Cmd/Ctrl+F`, case-insensitive match count, gutter indicators `>`/`*`, `n`/`N` cycling with `VList.scroll_to`, `Esc` clear).
- Implement `src/markdown/selection.blood` + `v.on_input` drag text selection + `ui.WindowHost.clipboard_write` copy + Copy Ref button.
- Implement `src/ui/modals.blood`: 3-stage live Sync progress modal (with cancel & auto-reload), Remove Bookmark confirmation (`[y/N]`), Quit confirmation (`[y/N]` waiting for bookmark flush & sync cancel), and Project Picker modal (native dialog on macOS; folder browser + recent projects on Linux).
- Complete `src/ui/keymap.blood` ensuring 100% input-safe Vim + Arrow + desktop shortcut parity.
- **Exit criteria:** 100% of rows in the Section 2 Parity Matrix are green and verified.

### Phase 6: Polish, Performance Audit, Packaging & Open-Source Release Prep
- Run Blood layout & allocation audits (`ui.lint_layout`, `ui.audit_frame_panes`, warm-frame zero-allocation checks for scroll/hover paths).
- Add GitHub Actions CI for `posh-blood` (headless tests + `blood check` + `blood lint` on Linux & macOS).
- Write complete open-source documentation (`README.md`, screenshots, build instructions, `CONTRIBUTING.md`, release artifact scripts).
- **Exit criteria:** Clean CI, documented reproducible builds for macOS & Linux, ready for public release.

---

## 10. Verification Plan

### 10.1 Automated Tests — Go (`skatkov/posh`)
```sh
cd /home/sk/Code/posh
go test ./...
go test -covermode=atomic -coverprofile=/tmp/posh-coverage.out ./cmd ./internal/... ./tui
go tool cover -func=/tmp/posh-coverage.out
golangci-lint run
GOOZE_DIFF=origin/main mise run gooze
mise exec go go:gooze.dev/pkg/gooze -- gooze report view --output .gooze-reports/run
```
Every package reported by `go test` must remain at **100.0% statement coverage** and **100% mutation coverage** on changed Go code.

### 10.2 Automated Tests — Blood (`../posh-blood`)
```sh
cd /home/sk/Code/posh-blood
blood test                    # Unit, state, parser, Ruby lexer, and FakeShell UI tests
blood check                   # Full type, ownership, and effect verification
blood lint                    # Style and lexicon checks
POSH_BIN=/home/sk/Code/posh/posh blood test tests/e2e_bridge_tests.blood
```
- **Headless UI interaction tests (`ui_headless_tests.blood`):** Drive `ui.Scene.open` with `ui.FakeShell`, `ui.OutlineText`, and `BridgeMock` to verify keyboard navigation (`j`/`k`, `f`, `/`, `b`, `n`/`N`, `Tab`, `Backspace`, `Esc`, `q`), bookmark confirmation, quit confirmation + flush, sync progress rendering, and link/outline jumps with zero GPU requirement.
- **Offscreen GPU smoke check:** Render real frames offscreen via `--headless-render` and verify non-empty pixels/layout with `ui.audit_frame_panes`.

### 10.3 Manual End-to-End Verification Checklist
1. Build `posh` (`go build -o /tmp/posh .`) and `posh-blood` (`blood build posh_blood.main -o /tmp/posh-blood`).
2. Launch `POSH_BIN=/tmp/posh /tmp/posh-blood /path/to/ruby-project`:
   - Test project with **no synced docs** → verify `Sync docsets now? [Yes/No]` prompt → run live 3-stage sync → verify progress updates, cancel behavior, and automatic docset reload.
   - Browse **Docsets** → filter with `f` → enter a gem → switch `Classes` / `Methods` (`::` vs `#`) / `Files` → open a guide and verify single-section wrapping layout.
   - Run **Global search** (`Cmd/Ctrl+K` / `/`) and **Docset-scoped search** → type fast to verify cancellation → verify title & RDoc snippet match highlights → bookmark a search result with `b`.
   - Open a rich document with **Ruby code blocks, tables, `<a id>` anchors, relative `.md` links, external `https://` links, and local images** → verify Ruby syntax colors, inline image rendering, outline jump, relative link navigation + Back/Forward + `Esc` collapse, external browser open, `/` in-doc find + `n`/`N`, drag text selection + clipboard paste, and Copy Code / Copy Ref.
   - Verify **Bookmarks** tab syncs bidirectionally with `posh` TUI (`.posh/bookmarks`), shows unavailable badges for missing gems/pages, and prompts confirmation on `b`/`x`.
   - Toggle **Dark / Light** theme, drag pane splitters, and trigger **Quit confirmation** (`q` / window close) while a bookmark write or sync is active to verify clean shutdown and zero orphaned `posh bridge` processes.
