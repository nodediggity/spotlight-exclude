# Contributing

Thanks for helping out. This is a small tool and we'd like to keep it that way: one Swift file, Foundation only, no package manager and no dependencies, so anyone can read the whole thing before running it.

## Building and testing

You need macOS and the Xcode Command Line Tools.

```sh
make build   # compiles to .build/spotlight-exclude
make test    # runs tests/smoke.sh against it
```

CI runs the same two commands for every pull request on macOS 15, 26 and 27 (Apple silicon) and macOS 26 (Intel). If you're on a version CI doesn't cover, mention in your PR that you ran `make test` there.

### Don't touch the real list in tests

`tests/smoke.sh` must never change the Search Privacy list of the person running it. Tests may only use `list`, `check`, `--help`, `--version`, usage errors, and `add`/`remove` with `--dry-run`. Put any files they need in the `mktemp -d` sandbox.

To try a real change by hand, use a throwaway folder and remove it afterwards:

```sh
mkdir -p /tmp/se-test
.build/spotlight-exclude add /tmp/se-test
.build/spotlight-exclude check /tmp/se-test
.build/spotlight-exclude remove /tmp/se-test
rmdir /tmp/se-test
```

## Making changes

- Match the style of the code around your change.
- Options, commands and exit codes are documented in two places: the `Text.help` string and [docs/usage.md](docs/usage.md). Keep them in sync.
- Add a smoke test for new behaviour when it can be tested without changing the real list.
- Bump `Text.version` only when cutting a release.

## Reporting breakage on a new macOS

The private functions can change between macOS releases. If the tool exits with status 3, or a change can't be confirmed, please open an issue with:

- the output of `sw_vers` and `uname -m`
- the full command and its output
- whether adding the same folder in System Settings › Spotlight › Search Privacy works

## Pull requests

1. Fork and create a branch from `main`.
2. Make your change, then run `make test`.
3. Describe what changed and how you tested it, including the macOS version.

By contributing, you agree that your contributions are licensed under the [MIT License](LICENSE).
