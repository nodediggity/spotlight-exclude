# spotlight-exclude

[![CI](https://github.com/nodediggity/spotlight-exclude/actions/workflows/ci.yml/badge.svg)](https://github.com/nodediggity/spotlight-exclude/actions/workflows/ci.yml)

> Manage Spotlight's Search Privacy list from the command line.

Spotlight indexes caches, build output and the folders coding agents rewrite constantly. `spotlight-exclude` adds, removes and lists the folders in **System Settings › Spotlight › Search Privacy**, so you can script what System Settings only lets you do one folder at a time.

## Documentation

- [Usage](docs/usage.md): commands, options, examples and exit codes
- [How it works](docs/how-it-works.md): the private API, how changes are confirmed, and path handling

## Getting Started

```sh
git clone https://github.com/nodediggity/spotlight-exclude.git
cd spotlight-exclude
make install
```

This installs to `~/.local/bin`. If that folder isn't on your `PATH`, `make install` prints the line to add to your shell profile. Run `make` to see all targets.

## Requirements

- macOS 15 or later, on Apple silicon or Intel
- Xcode Command Line Tools (`xcode-select --install`)

CI tests every change on macOS 15, 26 and 27.

`spotlight-exclude` relies on private macOS functions that could change in a future release. See [How it works](docs/how-it-works.md).

## Common Tasks

```sh
spotlight-exclude add ~/Library/Caches       # exclude a folder
spotlight-exclude list                       # show excluded folders
spotlight-exclude check ~/Library/Caches     # is it excluded?
spotlight-exclude remove ~/Library/Caches    # put it back in the index
spotlight-exclude add --skip-missing - < examples/agent-folders.txt
```

Add `-n` to `add` or `remove` to preview a change. See [Usage](docs/usage.md) for everything else.

## Contributing

Building, testing and pull request guidance lives in [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
