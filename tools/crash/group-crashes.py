#!/usr/bin/env python3
"""Group iOS crash logs so the most common crash gets fixed first.

Usage:
  python3 tools/crash/group-crashes.py <file or folder> [<file or folder> ...]

Reads .ips (JSON, iOS 15+) and .crash (text) files, also inside folders and Xcode Organizer
.xccrashpoint packages. Crashes with the same exception type and the same first frame in the
app's own code are one group. Prints a Markdown table, most frequent first, plus one example
file per group to hand to ios-debugger.

Frames without symbols show as <App>+0x<offset>. Those offsets only match within one build,
so unsymbolicated crashes from different builds may show up as separate groups.
Crashlytics: its CSV export is already grouped by issue, so you don't need this script for it.
"""
import json
import os
import re
import sys
from collections import OrderedDict

EXTS = (".ips", ".crash")


def find_files(paths):
    for p in paths:
        if os.path.isfile(p):
            if p.endswith(EXTS):
                yield p
        elif os.path.isdir(p):
            for root, _, files in os.walk(p):
                for f in sorted(files):
                    if f.endswith(EXTS):
                        yield os.path.join(root, f)
        else:
            print(f"warning: not found: {p}", file=sys.stderr)


# Frames that only show *how* the app died (abort, throw, crash reporters), not *where*.
PLUMBING = ("libsystem_kernel.dylib", "libsystem_pthread.dylib", "libsystem_c.dylib", "libc++abi.dylib",
            "libobjc.A.dylib", "libswiftCore.dylib", "libswift_Concurrency.dylib", "libdispatch.dylib",
            "CoreFoundation", "Foundation",
            "Sentry", "FirebaseCrashlytics", "Bugsnag")


def is_app_image(name, proc):
    # Debug builds from Xcode 16+ put the app's code in "<App>.debug.dylib".
    return name == proc or name == f"{proc}.debug.dylib"


def pick_frame(frame_lists, proc):
    """frame_lists: lists of (image name, label). First app frame wins; otherwise the first
    frame that isn't abort/throw plumbing, marked "(no app frame)"."""
    for frames in frame_lists:
        for image, label in frames:
            if is_app_image(image, proc):
                return label
    for frames in frame_lists:
        for image, label in frames:
            if image not in PLUMBING:
                return f"{image}: {label} (no app frame)"
    for frames in frame_lists:
        if frames:
            return f"{frames[0][0]}: {frames[0][1]} (no app frame)"
    return "?"


def parse_ips(text):
    first, _, rest = text.partition("\n")
    try:
        header = json.loads(first)
        body = json.loads(rest) if rest.strip() else header
    except json.JSONDecodeError:
        header = body = json.loads(text)
    if "exception" not in body and "threads" not in body:
        return None  # not a crash (e.g. a hang or jetsam report)
    exc = body.get("exception", {})
    exc_name = exc.get("type", "?")
    if exc.get("signal"):
        exc_name += f" ({exc['signal']})"
    proc = body.get("procName") or header.get("app_name") or "?"
    images = body.get("usedImages", [])

    def frames(raw):
        out = []
        for fr in raw or []:
            i = fr.get("imageIndex", -1)
            name = images[i].get("name", "?") if 0 <= i < len(images) else "?"
            out.append((name, fr.get("symbol") or f"{name}+0x{fr.get('imageOffset', 0):x}"))
        return out

    threads = body.get("threads", [])
    idx = body.get("faultingThread", 0)
    crashed = threads[idx].get("frames", []) if 0 <= idx < len(threads) else []
    # Where an uncaught exception was thrown is more useful than where abort() ran.
    frame = pick_frame([frames(body.get("lastExceptionBacktrace")), frames(crashed)], proc)
    term = body.get("termination") or {}
    return {
        "app": proc,
        "version": f"{header.get('app_version', '?')} ({header.get('build_version', '?')})",
        "os": header.get("os_version", body.get("osVersion", {}).get("train", "?")),
        "date": header.get("timestamp", body.get("captureTime", ""))[:10],
        "exception": exc_name,
        "frame": frame,
        "reason": term.get("indicator", ""),
    }


FRAME_RE = re.compile(r"^\d+\s+(\S+)\s+0x[0-9a-fA-F]+\s+(.*)$")


def parse_crash(text):
    def field(name):
        m = re.search(rf"^{name}:\s*(.+)$", text, re.M)
        return m.group(1).strip() if m else "?"

    proc = re.sub(r"\s*\[\d+\]$", "", field("Process"))
    exc = field("Exception Type")

    def section(title_re):
        m = re.search(rf"^{title_re}:.*?\n(.*?)(?:\n\s*\n|\Z)", text, re.M | re.S)
        out = []
        for line in (m.group(1).splitlines() if m else []):
            fm = FRAME_RE.match(line.strip())
            if fm:
                out.append((fm.group(1), re.sub(r"\s*\+\s*\d+$", "", fm.group(2))))  # drop "+ 52"
        return out

    frame = pick_frame([section("Last Exception Backtrace"), section(r"Thread \d+ Crashed")], proc)
    return {
        "app": proc,
        "version": field("Version"),
        "os": field("OS Version"),
        "date": field("Date/Time")[:10],
        "exception": exc,
        "frame": frame,
        "reason": field("Termination Reason") if "Termination Reason" in text else "",
    }


def main():
    if len(sys.argv) < 2:
        print(__doc__.strip(), file=sys.stderr)
        sys.exit(1)
    groups = OrderedDict()
    skipped = 0
    for path in find_files(sys.argv[1:]):
        try:
            with open(path, encoding="utf-8", errors="replace") as f:
                text = f.read()
            info = parse_ips(text) if path.endswith(".ips") else parse_crash(text)
        except Exception as e:  # one bad file shouldn't stop the rest
            print(f"warning: could not read {path}: {e}", file=sys.stderr)
            info = None
        if not info:
            skipped += 1
            continue
        key = (info["app"], info["exception"], info["frame"])
        g = groups.setdefault(key, {"count": 0, "versions": set(), "os": set(), "dates": [], "example": path, "reason": info["reason"]})
        g["count"] += 1
        g["versions"].add(info["version"])
        g["os"].add(info["os"])
        if info["date"]:
            g["dates"].append(info["date"])

    total = sum(g["count"] for g in groups.values())
    if not total:
        print("No crash logs found (.ips / .crash)." + (f" Skipped {skipped} non-crash files." if skipped else ""))
        return
    print(f"{total} crashes in {len(groups)} groups" + (f" ({skipped} files skipped: not crashes or unreadable)" if skipped else "") + "\n")
    print("| # | Count | App | Exception | First app frame | Versions | iOS | Seen | Example file |")
    print("|---|---|---|---|---|---|---|---|---|")
    ranked = sorted(groups.items(), key=lambda kv: -kv[1]["count"])
    for i, ((app, exc, frame), g) in enumerate(ranked, 1):
        seen = f"{min(g['dates'])} → {max(g['dates'])}" if g["dates"] else "?"
        cell = lambda s: str(s).replace("|", "\\|")
        print(f"| {i} | {g['count']} | {cell(app)} | {cell(exc)} | `{cell(frame)}` | {cell(', '.join(sorted(g['versions'])))} | "
              f"{cell(', '.join(sorted(g['os'])))} | {seen} | {cell(g['example'])} |")


if __name__ == "__main__":
    main()
