# How it works

## The private API

System Settings manages the Search Privacy list through two undocumented functions in CoreServices:

```c
CFArrayRef _MDCopyExclusionList(void);
?          _MDSetExclusion(CFStringRef path, Boolean exclude);
```

`spotlight-exclude` looks them up at run time with `dlopen` and `dlsym`, so it builds on any macOS. If a macOS update removes or renames them, it exits with status 3 and changes nothing.

## Confirming changes

The return value of `_MDSetExclusion` isn't documented, and public code disagrees on what it means, so the tool ignores it. After sending a change it reads the list back until the change shows up. If `mds` drops a request, the tool sends it again, for up to four rounds. A change it can't confirm is reported as failed with exit status 1.

## Paths

- Symbolic links are resolved before a path is stored, the way System Settings does it.
- `remove` also matches the path as typed, in case a link changed after the folder was added.
- If you add a parent and its child in one go, only the parent is added.
- Excluding `/` or your home folder would hide almost everything from Spotlight, so `add` refuses unless you pass `--force`.

## Permissions

No sudo is needed. Under sudo, `~` would point at root's home folder, so don't use it.

You can always check or undo the result in **System Settings › Spotlight › Search Privacy**.
