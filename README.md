# spotlight-exclude

List, add and remove folders in **System Settings › Spotlight › Search Privacy** from the command line.

Spotlight indexes everything it can reach, including caches, build output and the folders coding agents rewrite constantly. Excluding those folders keeps `mds` and `mdworker` quiet and search results clean. System Settings only lets you add them one at a time through a file picker. This tool lets you script it.

```console
$ spotlight-exclude add ~/Library/Caches ~/.claude
added: /Users/you/Library/Caches (from ~/Library/Caches)
added: /Users/you/.claude (from ~/.claude)

$ spotlight-exclude list
/Users/you/Library/Caches
/Users/you/.claude
```

> [!WARNING]
> This tool calls private, undocumented CoreServices functions (`_MDCopyExclusionList` and `_MDSetExclusion`), the same ones System Settings uses. A macOS update could remove or change them. If that happens, the tool exits with status 3 and changes nothing.

## Requirements

- macOS
- Swift: the Xcode Command Line Tools (`xcode-select --install`) or Xcode

No sudo is needed. Don't run it under sudo, because `~` would then mean root's home folder.

## Install

```sh
git clone https://github.com/nodediggity/spotlight-exclude.git
cd spotlight-exclude
make install                  # installs to ~/.local/bin
make install PREFIX=/usr/local  # or somewhere else
make                          # list all targets
```

`~/.local/bin` isn't on the `PATH` by default on macOS. If `make install` says so, add it to your shell profile (zsh shown; use `~/.bash_profile` for bash) and open a new terminal:

```sh
echo 'export PATH="$HOME/.local/bin:$PATH"' >> ~/.zshrc
```

To remove the tool, run `make uninstall` with the same `PREFIX`.

You can also run the script without installing it. Swift compiles it on every run, which takes a second or two:

```sh
./spotlight-exclude.swift list
```

## Usage

```
spotlight-exclude <command> [options] [path ...]
```

| Command | What it does |
|---|---|
| `list` | Print the Search Privacy list, one folder per line. `--json` prints a JSON array. |
| `add PATH...` | Exclude folders from Spotlight. |
| `remove PATH...` | Put folders back into the Spotlight index. |
| `check PATH...` | Report whether each folder is excluded, directly or through an excluded parent. Exits 1 if any is not. |

| Option | Meaning |
|---|---|
| `-n`, `--dry-run` | Show what would change without changing it. |
| `--create` | `add`: create missing folders first, so they are excluded before anything is written to them. |
| `--skip-missing` | `add`: skip missing folders instead of failing. |
| `--force` | `add`: allow excluding `/` or your home folder. |
| `--json` | `list`: print a JSON array. |
| `-h`, `--help` | Show help. |
| `--version` | Show the version. |

Paths may be relative or start with `~`. A path of `-` reads paths from standard input, one per line, skipping blank lines and lines that start with `#`.

### Examples

```sh
# Preview, then exclude
spotlight-exclude add -n ~/Code/*/node_modules
spotlight-exclude add ~/Code/*/node_modules

# Is this folder indexed?
spotlight-exclude check ~/Library/Caches/Homebrew
# excluded through /Users/you/Library/Caches: /Users/you/Library/Caches/Homebrew

# Undo
spotlight-exclude remove ~/.claude

# Back up the list and restore it on another Mac
spotlight-exclude list > spotlight-exclusions.txt
spotlight-exclude add --skip-missing - < spotlight-exclusions.txt
```

### Excluding coding agent folders

[`examples/agent-folders.txt`](examples/agent-folders.txt) lists the caches and state folders that common coding agents and package managers churn:

```sh
# Exclude the ones that exist
spotlight-exclude add --skip-missing - < examples/agent-folders.txt

# Or create them all now, so they are excluded before any tool writes to them
spotlight-exclude add --create - < examples/agent-folders.txt
```

Copy the file and edit it to suit your setup.

## Exit status

| Code | Meaning |
|---|---|
| 0 | Success, including no change |
| 1 | A path was invalid or missing, a change could not be confirmed, or (`check`) a folder is not excluded |
| 3 | The private CoreServices functions are not available on this macOS version |
| 64 | Invalid command-line arguments |

## How it works

- The tool loads `_MDCopyExclusionList` and `_MDSetExclusion` from CoreServices at run time with `dlopen`/`dlsym`, so it builds on any macOS and fails cleanly where they are missing.
- It doesn't trust the return value of `_MDSetExclusion`. After each change it reads the list back and polls until the change shows up, sending it again for up to four rounds if `mds` dropped the request. A change it can't confirm is reported as failed.
- Symbolic links are resolved before storing, the way System Settings does it, so `/tmp/x` is stored as `/private/tmp/x`. `remove` also matches the unresolved path, in case a link changed after the folder was added.
- A folder inside an already excluded folder is reported as covered and not added again. If you add a parent and its child in one go, only the parent is added.
- It refuses to exclude `/` or your home folder unless you pass `--force`, since that would hide almost everything from Spotlight.

You can always check or undo the result in System Settings › Spotlight › Search Privacy.

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
