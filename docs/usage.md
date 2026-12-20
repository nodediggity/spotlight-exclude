# Usage

```
spotlight-exclude <command> [options] [path ...]
```

## Commands

| Command | What it does |
|---|---|
| `list` | Print the Search Privacy list, one folder per line. |
| `add PATH...` | Exclude folders from Spotlight. |
| `remove PATH...` | Put folders back into the Spotlight index. |
| `check PATH...` | Report whether each folder is excluded, directly or through an excluded parent. |

## Options

| Option | Meaning |
|---|---|
| `-n`, `--dry-run` | Show what would change without changing it. |
| `--create` | `add`: create missing folders first, so they are excluded before anything is written to them. |
| `--skip-missing` | `add`: skip missing folders instead of failing. |
| `--force` | `add`: allow excluding `/` or your home folder. |
| `--json` | `list`: print a JSON array. |
| `-h`, `--help` | Show help. |
| `--version` | Show the version. |

## Paths

Paths may be relative or start with `~`. Symbolic links are resolved, so `/tmp/x` is stored as `/private/tmp/x`.

A path of `-` reads paths from standard input, one per line. Blank lines and lines starting with `#` are skipped.

A folder inside an excluded folder is already excluded, so `add` reports it as covered and leaves the list unchanged.

## Examples

Preview a change, then make it:

```sh
spotlight-exclude add -n ~/Library/Caches
spotlight-exclude add ~/Library/Caches
```

Check whether a folder is indexed:

```sh
$ spotlight-exclude check ~/Library/Caches/Homebrew
excluded through /Users/you/Library/Caches: /Users/you/Library/Caches/Homebrew
```

Undo:

```sh
spotlight-exclude remove ~/Library/Caches
```

Back up the list and restore it on another Mac:

```sh
spotlight-exclude list > exclusions.txt
spotlight-exclude add --skip-missing - < exclusions.txt
```

### Coding agent and local model folders

[`examples/agent-folders.txt`](../examples/agent-folders.txt) lists the cache and state folders that common coding agents and package managers rewrite constantly, plus the default model folders for Hugging Face, Ollama and LM Studio. Copy it and edit it to suit your setup.

```sh
# Exclude the folders that exist
spotlight-exclude add --skip-missing - < examples/agent-folders.txt

# Or create them all now, so they are excluded before any tool writes to them
spotlight-exclude add --create - < examples/agent-folders.txt
```

### Time Machine

`spotlight-exclude` only changes Spotlight. Time Machine keeps its own list, which macOS manages with `tmutil`. Model weights can be downloaded again, so they are good candidates:

```sh
for d in ~/.cache/huggingface ~/.ollama/models ~/.lmstudio/models; do
    if [ -d "$d" ]; then tmutil addexclusion "$d"; fi
done
```

Models you fine-tuned or created yourself can't be downloaded again. If you keep any in these folders, leave that folder in your backups or save a copy elsewhere first.

Check a folder with `tmutil isexcluded PATH` and undo with `tmutil removeexclusion PATH`.

Think twice before doing this to agent folders such as `~/.claude` or `~/.codex`. They hold settings and session history as well as caches, and an excluded folder can't be restored from a backup. Leaving them out of Spotlight doesn't affect backups.

## Exit status

| Code | Meaning |
|---|---|
| 0 | Success, including no change |
| 1 | A path was invalid or missing, a change could not be confirmed, or (`check`) a folder is not excluded |
| 3 | The private CoreServices functions are not available on this macOS version |
| 64 | Invalid command-line arguments |
