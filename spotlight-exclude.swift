#!/usr/bin/env swift
//
// spotlight-exclude: list, add and remove folders in
// System Settings > Spotlight > Search Privacy from the command line.
//
// It calls the private CoreServices (Metadata.framework) functions that
// System Settings uses:
//
//     CFArrayRef _MDCopyExclusionList(void);
//     ?          _MDSetExclusion(CFStringRef path, Boolean exclude);
//
// Apple does not document these functions. The script looks them up at run
// time and exits with status 3 if they are missing. It does not trust the
// return value of _MDSetExclusion (public code disagrees on what it is), and
// confirms every change by reading the list back, sending again if mds
// dropped the request.
//
// Run it as a script (compiles on every run, ~1-2 s):
//     swift spotlight-exclude.swift list
// Or compile and install it once (needs the Xcode Command Line Tools):
//     make install                    # to ~/.local/bin
//     swiftc -O spotlight-exclude.swift -o ~/.local/bin/spotlight-exclude
//
// No sudo is needed. Under sudo, ~ would point at root's home folder.

import Foundation

enum Code {
    static let ok: Int32 = 0
    static let failure: Int32 = 1
    static let unavailable: Int32 = 3
    static let usage: Int32 = 64
}

enum Text {
    static let version = "spotlight-exclude 1.0.0"
    static let help = """
    usage: spotlight-exclude <command> [options] [path ...]

    commands
      list               Print the Search Privacy list, one folder per line.
      add PATH...        Exclude folders from Spotlight.
      remove PATH...     Put folders back into the Spotlight index.
      check PATH...      Report whether each folder is excluded, directly or
                         through an excluded parent. Exits 1 if any is not.

    A PATH of "-" reads paths from standard input, one per line. Blank lines
    and lines starting with # are skipped, and a leading ~ is expanded.

    options
      -n, --dry-run      Show what would change without changing it.
          --create       add: create missing folders first, so they are
                         excluded before anything is written to them.
          --skip-missing add: skip missing folders instead of failing.
          --force        add: allow excluding / or your home folder.
          --json         list: print a JSON array.
      -h, --help         Show this help.
          --version      Show the version.

    Paths may be relative or start with ~. Symbolic links are resolved, so
    /tmp/x is stored as /private/tmp/x. A folder inside an already excluded
    folder is reported as covered and not added again.

    exit status
      0   success, including no change
      1   a path was invalid or missing, a change could not be confirmed,
          or (check) a folder is not excluded
      3   the private CoreServices functions are not available
      64  invalid command-line arguments
    """
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ d: String) { description = d }
}

func stderr(_ s: String) {
    FileHandle.standardError.write(Data((s + "\n").utf8))
}

func die(_ s: String, _ code: Int32) -> Never {
    stderr("spotlight-exclude: " + s)
    exit(code)
}

// MARK: - The private API

final class SearchPrivacy {
    private typealias CopyFn = @convention(c) () -> Unmanaged<CFTypeRef>?
    // The real return type is undocumented. Reading it as Int32 is harmless
    // on arm64 and x86_64; the value is only shown, never relied on.
    private typealias SetFn = @convention(c) (CFString, UInt8) -> Int32

    private static let frameworks = [
        "/System/Library/Frameworks/CoreServices.framework/CoreServices",
        "/System/Library/Frameworks/CoreServices.framework/Frameworks/Metadata.framework/Metadata",
    ]

    private let copyFn: CopyFn
    private let setFn: SetFn

    init() throws {
        var reasons: [String] = []
        var found: (copy: UnsafeMutableRawPointer, set: UnsafeMutableRawPointer)?
        for path in Self.frameworks where found == nil {
            guard let handle = dlopen(path, RTLD_NOW) else {
                reasons.append("cannot load \(path)")
                continue
            }
            // The handle stays open for the life of the process.
            if let copy = dlsym(handle, "_MDCopyExclusionList"),
               let set = dlsym(handle, "_MDSetExclusion") {
                found = (copy, set)
            } else {
                reasons.append("_MDCopyExclusionList/_MDSetExclusion not in \(path)")
            }
        }
        guard let found else { throw Failure(reasons.joined(separator: "; ")) }
        copyFn = unsafeBitCast(found.copy, to: CopyFn.self)
        setFn = unsafeBitCast(found.set, to: SetFn.self)
    }

    /// The current list. A NULL result is retried briefly and then treated
    /// as an empty list.
    func list() throws -> [String] {
        for attempt in 1...3 {
            if let unmanaged = copyFn() {
                let obj = unmanaged.takeRetainedValue()
                guard CFGetTypeID(obj) == CFArrayGetTypeID() else {
                    throw Failure("_MDCopyExclusionList did not return an array")
                }
                if let paths = obj as? [String] { return paths.map(trimTrailingSlash) }
                if let urls = obj as? [URL] { return urls.map { trimTrailingSlash($0.path) } }
                throw Failure("_MDCopyExclusionList returned entries that are not paths")
            }
            if attempt < 3 { usleep(UInt32(100_000 * attempt)) }
        }
        return []
    }

    @discardableResult
    func set(_ path: String, excluded: Bool) -> Int32 {
        setFn(path as CFString, excluded ? 1 : 0)
    }

    /// Sends every change, then polls the list until each one shows up.
    /// Changes that do not show up are sent again, up to four rounds.
    /// Returns the paths that could not be confirmed.
    func apply(_ paths: [String], excluded: Bool) -> [String] {
        var pending = paths
        for round in 1...4 where !pending.isEmpty {
            for p in pending { set(p, excluded: excluded) }
            let deadline = Date().addingTimeInterval(Double(round) * 2)
            repeat {
                usleep(250_000)
                if let current = try? Set(list()) {
                    pending.removeAll { current.contains($0) == excluded }
                }
            } while !pending.isEmpty && Date() < deadline
        }
        return pending
    }
}

// MARK: - Paths

func trimTrailingSlash(_ p: String) -> String {
    var s = p
    while s.count > 1 && s.hasSuffix("/") { s.removeLast() }
    return s
}

var home: String {
    ProcessInfo.processInfo.environment["HOME"] ?? NSHomeDirectory()
}

func realPath(_ p: String) -> String? {
    guard let r = realpath(p, nil) else { return nil }
    defer { free(r) }
    return String(cString: r)
}

func lexicallyNormalized(_ absolute: String) -> String {
    var out: [Substring] = []
    for c in absolute.split(separator: "/") {
        if c == "." { continue }
        if c == ".." { if !out.isEmpty { out.removeLast() }; continue }
        out.append(c)
    }
    return "/" + out.joined(separator: "/")
}

func join(_ base: String, _ tail: [String]) -> String {
    if tail.isEmpty { return base }
    return (base == "/" ? "" : base) + "/" + tail.joined(separator: "/")
}

struct Target {
    let input: String       // what the user typed
    let lexical: String     // absolute, without resolving links
    let path: String        // absolute, links resolved: what gets stored
    let exists: Bool
    let isDirectory: Bool

    var label: String { input == path ? path : "\(path) (from \(input))" }
}

func resolve(_ arg: String) throws -> Target {
    var p = arg
    if p == "~" {
        p = home
    } else if p.hasPrefix("~/") {
        p = home + String(p.dropFirst(1))
    } else if p.hasPrefix("~") {
        throw Failure("\(arg): ~user paths are not supported")
    }
    if p.isEmpty { throw Failure("empty path") }
    if !p.hasPrefix("/") { p = FileManager.default.currentDirectoryPath + "/" + p }
    let lexical = lexicallyNormalized(p)

    if let r = realPath(p) {
        var isDir: ObjCBool = false
        _ = FileManager.default.fileExists(atPath: r, isDirectory: &isDir)
        return Target(input: arg, lexical: lexical, path: r, exists: true, isDirectory: isDir.boolValue)
    }
    // Missing: resolve the deepest folder that does exist and keep the rest.
    var comps = lexical.split(separator: "/").map(String.init)
    var tail: [String] = []
    while !comps.isEmpty {
        if let r = realPath("/" + comps.joined(separator: "/")) {
            return Target(input: arg, lexical: lexical, path: join(r, tail), exists: false, isDirectory: false)
        }
        tail.insert(comps.removeLast(), at: 0)
    }
    return Target(input: arg, lexical: lexical, path: lexical, exists: false, isDirectory: false)
}

/// The list entry that excludes `path`: the path itself or a parent folder.
func coveringEntry(_ path: String, _ list: [String]) -> String? {
    if list.contains(path) { return path }
    return list.first { $0 == "/" || path.hasPrefix($0 + "/") }
}

// MARK: - Arguments

struct Options {
    var command = ""
    var paths: [String] = []
    var dryRun = false
    var create = false
    var skipMissing = false
    var force = false
    var json = false
}

func parse(_ args: [String]) -> Options {
    var o = Options()
    var positional: [String] = []
    var onlyPositional = false
    for a in args {
        if onlyPositional || a == "-" || !a.hasPrefix("-") { positional.append(a); continue }
        switch a {
        case "--": onlyPositional = true
        case "-n", "--dry-run": o.dryRun = true
        case "--create": o.create = true
        case "--skip-missing": o.skipMissing = true
        case "--force": o.force = true
        case "--json": o.json = true
        case "-h", "--help": print(Text.help); exit(Code.ok)
        case "--version": print(Text.version); exit(Code.ok)
        default: die("unknown option \(a)\n\n" + Text.help, Code.usage)
        }
    }
    guard let command = positional.first else { die("missing command\n\n" + Text.help, Code.usage) }
    o.command = command
    if command == "list" && positional.count > 1 { die("list takes no paths", Code.usage) }
    for p in positional.dropFirst() {
        if p == "-" {
            while let line = readLine() {
                let t = line.trimmingCharacters(in: .whitespaces)
                if !t.isEmpty && !t.hasPrefix("#") { o.paths.append(t) }
            }
        } else {
            o.paths.append(p)
        }
    }
    if o.create && o.skipMissing { die("--create and --skip-missing cannot be used together", Code.usage) }
    return o
}

// MARK: - Commands

func resolveAll(_ args: [String]) -> (targets: [Target], ok: Bool) {
    var ok = true
    var seen = Set<String>()
    var targets: [Target] = []
    for a in args {
        do {
            let t = try resolve(a)
            if seen.insert(t.path).inserted { targets.append(t) }
        } catch {
            stderr("invalid: \(error)")
            ok = false
        }
    }
    return (targets, ok)
}

func cmdList(_ api: SearchPrivacy, _ o: Options) throws -> Int32 {
    let entries = try api.list()
    if o.json {
        let data = try JSONSerialization.data(withJSONObject: entries, options: [.prettyPrinted, .withoutEscapingSlashes])
        print(String(decoding: data, as: UTF8.self))
    } else {
        entries.forEach { print($0) }
    }
    return Code.ok
}

func cmdAdd(_ api: SearchPrivacy, _ o: Options) throws -> Int32 {
    let (targets, resolvedOK) = resolveAll(o.paths)
    var ok = resolvedOK
    let current = try api.list()
    var toAdd: [Target] = []
    // Paths already handled by this run, so a parent and its child in the
    // same batch do not both get added.
    var planned: [String] = []

    for t in targets.sorted(by: { $0.path.count < $1.path.count }) {
        if !o.force && (t.path == "/" || t.path == (realPath(home) ?? home)) {
            stderr("refused: \(t.label) would hide everything under it from Spotlight; use --force if you mean it")
            ok = false; continue
        }
        if let parent = coveringEntry(t.path, current) {
            print(parent == t.path ? "already excluded: \(t.label)" : "covered by \(parent): \(t.label)")
            continue
        }
        if let parent = coveringEntry(t.path, planned) {
            print("covered by \(parent): \(t.label)")
            continue
        }
        if t.exists && !t.isDirectory {
            stderr("not a folder: \(t.label)")
            ok = false; continue
        }
        if !t.exists {
            if o.skipMissing { print("skipped, does not exist: \(t.label)"); continue }
            if !o.create {
                stderr("does not exist: \(t.label) (use --create or --skip-missing)")
                ok = false; continue
            }
            if o.dryRun {
                print("would create: \(t.path)")
            } else {
                do {
                    try FileManager.default.createDirectory(atPath: t.path, withIntermediateDirectories: true)
                    print("created: \(t.path)")
                } catch {
                    stderr("could not create \(t.path): \(error.localizedDescription)")
                    ok = false; continue
                }
            }
        }
        toAdd.append(t)
        planned.append(t.path)
    }

    if o.dryRun {
        toAdd.forEach { print("would add: \($0.label)") }
        return ok ? Code.ok : Code.failure
    }
    let failed = Set(api.apply(toAdd.map(\.path), excluded: true))
    for t in toAdd {
        if failed.contains(t.path) {
            stderr("failed, not in the list after retrying: \(t.label)")
            ok = false
        } else {
            print("added: \(t.label)")
        }
    }
    return ok ? Code.ok : Code.failure
}

func cmdRemove(_ api: SearchPrivacy, _ o: Options) throws -> Int32 {
    let (targets, resolvedOK) = resolveAll(o.paths)
    var ok = resolvedOK
    let current = try api.list()
    var toRemove: [(entry: String, target: Target)] = []

    for t in targets {
        // Match the stored form, or the unresolved form in case the entry was
        // added through a link that has since changed.
        if let entry = [t.path, t.lexical].first(where: { current.contains($0) }) {
            if !toRemove.contains(where: { $0.entry == entry }) { toRemove.append((entry, t)) }
        } else if let parent = coveringEntry(t.path, current) {
            print("not in the list, but excluded through \(parent): \(t.label)")
        } else {
            print("not in the list: \(t.label)")
        }
    }

    if o.dryRun {
        toRemove.forEach { print("would remove: \($0.entry)") }
        return ok ? Code.ok : Code.failure
    }
    let failed = Set(api.apply(toRemove.map(\.entry), excluded: false))
    for r in toRemove {
        if failed.contains(r.entry) {
            stderr("failed, still in the list after retrying: \(r.entry)")
            ok = false
        } else {
            print("removed: \(r.entry)")
        }
    }
    return ok ? Code.ok : Code.failure
}

func cmdCheck(_ api: SearchPrivacy, _ o: Options) throws -> Int32 {
    let (targets, resolvedOK) = resolveAll(o.paths)
    var ok = resolvedOK
    let current = try api.list()
    for t in targets {
        if let parent = coveringEntry(t.path, current) {
            print(parent == t.path ? "excluded: \(t.label)" : "excluded through \(parent): \(t.label)")
        } else {
            print("not excluded: \(t.label)")
            ok = false
        }
    }
    return ok ? Code.ok : Code.failure
}

// MARK: - Main

func main() -> Never {
    let o = parse(Array(CommandLine.arguments.dropFirst()))
    let commands: [String: (SearchPrivacy, Options) throws -> Int32] = [
        "list": cmdList, "add": cmdAdd, "remove": cmdRemove, "check": cmdCheck,
    ]
    guard let run = commands[o.command] else { die("unknown command \(o.command)\n\n" + Text.help, Code.usage) }
    if o.command != "list" && o.paths.isEmpty { die("\(o.command) needs at least one path", Code.usage) }
    if o.command != "list" && o.json { die("--json only works with list", Code.usage) }

    let api: SearchPrivacy
    do { api = try SearchPrivacy() } catch { die("private CoreServices functions not available: \(error)", Code.unavailable) }

    do { exit(try run(api, o)) } catch { die("\(error)", Code.failure) }
}

main()
