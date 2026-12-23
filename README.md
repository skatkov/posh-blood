# posh-blood

A native desktop GUI for [POSH](https://poshtui.com), written in [Blood](https://github.com/anomalyco/blood).

The `posh` backend will be released as open source soon as well.

![posh-blood](screenshot.png)

## Features

- Multi-pane Ruby & gem documentation browser (Docsets, Bookmarks, Markdown reader, and Document Outline)
- Global and docset-scoped full-text & symbol search (`Ctrl/Cmd+K` or `/`)
- Vim + desktop keyboard navigation, in-document find, bookmarks, and live docset sync
- Ruby syntax highlighting, Nord dark and light themes

## Build & Run

Requires [Blood](https://github.com/anomalyco/blood) (`v0.0.20`) and a `posh` binary with `posh bridge` support. On Linux, launching the GUI also requires [`wgpu-native`](https://github.com/gfx-rs/wgpu-native) v29.

```sh
blood pkg fetch
BLOOD_CC="$PWD/scripts/blood-cc.sh" blood build posh_blood.main -o ./posh-blood
./posh-blood --posh-bin /path/to/posh /path/to/ruby-project
```

Run checks and tests:

```sh
BLOOD_CC="$PWD/scripts/blood-cc.sh" blood check
BLOOD_CC="$PWD/scripts/blood-cc.sh" blood lint src/
POSH_BIN=/path/to/posh BLOOD_CC="$PWD/scripts/blood-cc.sh" blood test
```

## License

MIT — see [LICENSE](LICENSE).
