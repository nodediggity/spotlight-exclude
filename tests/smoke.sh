#!/usr/bin/env bash
#
# Smoke tests for spotlight-exclude. These never change the real Search
# Privacy list: they only read it or use --dry-run.
#
#     BIN=.build/spotlight-exclude tests/smoke.sh

set -u

BIN="${BIN:-.build/spotlight-exclude}"
if [[ ! -x "$BIN" ]]; then
    echo "not executable: $BIN (run make build)" >&2
    exit 2
fi

SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT
SANDBOX="$(cd "$SANDBOX" && pwd -P)"
TMPNAME="spotlight-exclude-test-$$"

passed=0
failed=0
out=""
status=0

# run ARGS... : runs the binary, capturing combined output and exit status.
run() {
    out="$("$BIN" "$@" 2>&1)"
    status=$?
}

# expect NAME STATUS [TEXT] : checks the last run.
expect() {
    local name="$1" want="$2" text="${3:-}"
    if [[ "$status" != "$want" ]]; then
        echo "FAIL $name: exit $status, want $want"
        echo "$out" | sed 's/^/     | /'
        failed=$((failed + 1))
    elif [[ -n "$text" && "$out" != *"$text"* ]]; then
        echo "FAIL $name: output lacks \"$text\""
        echo "$out" | sed 's/^/     | /'
        failed=$((failed + 1))
    else
        echo "ok   $name"
        passed=$((passed + 1))
    fi
}

# Help and version
run --help;                          expect "help" 0 "usage:"
run --version;                       expect "version" 0 "spotlight-exclude "

# Usage errors
run;                                 expect "missing command" 64 "missing command"
run frobnicate;                      expect "unknown command" 64 "unknown command"
run list --bogus;                    expect "unknown option" 64 "unknown option"
run add;                             expect "add without paths" 64 "needs at least one path"
run add --create --skip-missing x;   expect "create with skip-missing" 64 "cannot be used together"
run add --json "$SANDBOX";           expect "json with add" 64 "--json only works with list"
run list foo;                        expect "list with paths" 64 "list takes no paths"

# Reading the list
run list;                            expect "list" 0
run list --json;                     expect "list --json" 0 "["
if printf '%s' "$out" | python3 -c 'import json, sys; assert isinstance(json.load(sys.stdin), list)' 2>/dev/null; then
    status=0
else
    status=1
fi
expect "list --json parses" 0

run check "$SANDBOX";                expect "check not excluded" 1 "not excluded: $SANDBOX"

# add, dry run
touch "$SANDBOX/file"
run add -n "$SANDBOX/file";          expect "add file" 1 "not a folder:"
run add -n "$SANDBOX/missing";       expect "add missing" 1 "does not exist:"
run add -n --skip-missing "$SANDBOX/missing"
expect "add --skip-missing" 0 "skipped, does not exist:"
run add -n --create "$SANDBOX/new/deeper"
expect "add --create" 0 "would create: $SANDBOX/new/deeper"
status=0; [[ -e "$SANDBOX/new" ]] && status=1
expect "dry run creates nothing" 0
run add -n "$SANDBOX";               expect "add folder" 0 "would add: $SANDBOX"
run add -n "~";                      expect "refuse home" 1 "refused:"
run add -n /;                        expect "refuse root" 1 "refused:"
run add -n --create "/tmp/$TMPNAME"; expect "resolve /tmp link" 0 "would add: /private/tmp/$TMPNAME"

mkdir -p "$SANDBOX/parent/child"
run add -n "$SANDBOX/parent/child" "$SANDBOX/parent"
expect "child covered by parent" 0 "covered by $SANDBOX/parent:"

mkdir -p "$SANDBOX/a" "$SANDBOX/b"
out="$(printf '# comment\n\n  %s  \n%s\n# %s\n' "$SANDBOX/a" "$SANDBOX/b" "$SANDBOX/c" | "$BIN" add -n - 2>&1)"
status=$?
expect "stdin paths" 0 "would add: $SANDBOX/a"
expect "stdin second path" 0 "would add: $SANDBOX/b"
status=0; [[ "$out" == *"$SANDBOX/c"* ]] && status=1
expect "stdin skips comments" 0

out="$(cd "$SANDBOX" && "$OLDPWD/$BIN" add -n a 2>&1)"
status=$?
expect "relative path" 0 "would add: $SANDBOX/a (from a)"

# remove, dry run
run remove -n "$SANDBOX";            expect "remove not listed" 0 "not in the list: $SANDBOX"

echo
echo "$passed passed, $failed failed"
[[ "$failed" == 0 ]]
