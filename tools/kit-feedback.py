#!/usr/bin/env python3
"""Send an app's new kit feedback (Docs/KitFeedback.md) to the kit maintainer.

Run through `ios-kit feedback`, not directly:
  ios-kit feedback [app folder] [--dry-run] [--yes] [--repo owner/name] [--local DIR] [--with-app-name]

Default destination: GitHub issues (label "kit-feedback") on the kit's own repo (its git
remote). Override with --repo / IOS_KIT_FEEDBACK_REPO, or write files instead with
--local DIR / IOS_KIT_FEEDBACK_DIR. Every send shows a preview and asks first (--yes skips).
Sent entries change from `new` to `sent #<issue>` (or `sent local`) in the app's file.
"""
import argparse
import datetime
import os
import re
import subprocess
import sys

HEADER = re.compile(r"^## (F\d+) · (.+?) · (\d{4}-\d{2}-\d{2})\s*$")
LABEL = "kit-feedback"


def die(msg, code=1):
    print(f"ios-kit feedback: {msg}", file=sys.stderr)
    sys.exit(code)


def run(cmd, **kw):
    return subprocess.run(cmd, capture_output=True, text=True, **kw)


def parse(text):
    """Entries outside code fences: list of dicts with id, status, date, body, line index."""
    lines = text.split("\n")
    entries, cur, fence = [], None, False
    for i, line in enumerate(lines):
        if line.lstrip().startswith("```"):
            fence = not fence
            if cur:
                cur["body"].append(line)
            continue
        m = None if fence else HEADER.match(line)
        if m:
            cur = {"id": m.group(1), "status": m.group(2).strip(), "date": m.group(3),
                   "line": i, "body": []}
            entries.append(cur)
        elif not fence and line.startswith("## ") or (not fence and line.startswith("<!--") and cur):
            cur = None
        elif cur is not None:
            cur["body"].append(line)
    for e in entries:
        while e["body"] and not e["body"][-1].strip():
            e["body"].pop()
        e["fields"] = {}
        for b in e["body"]:
            fm = re.match(r"^- ([A-Za-z ]+): (.*)$", b)
            if fm:
                e["fields"][fm.group(1).strip().lower()] = fm.group(2).strip()
    return lines, entries


def kit_repo(kit):
    url = run(["git", "-C", kit, "remote", "get-url", "origin"]).stdout.strip()
    m = re.search(r"github\.com[:/]([^/]+/[^/]+?)(?:\.git)?/?$", url)
    return m.group(1) if m else None


def kit_version(kit):
    return run(["git", "-C", kit, "log", "-1", "--format=%h"]).stdout.strip() or "unknown"


def title_for(e):
    agent = e["fields"].get("agent", "kit").split(" (")[0]
    what = e["fields"].get("what happened", "").rstrip(".")
    if len(what) > 72:
        what = what[:71].rstrip() + "…"
    return f"[{agent}] {what or e['id']}"


def body_for(e, app_label, kit_ver):
    return ("\n".join(e["body"]).strip() + "\n\n---\n"
            f"Sent with `ios-kit feedback` · entry {e['id']} from {app_label} · "
            f"{e['date']} · kit {kit_ver}\n")


def ask(question):
    try:
        with open("/dev/tty") as tty:
            sys.stdout.write(question)
            sys.stdout.flush()
            return tty.readline().strip().lower() in ("y", "yes")
    except OSError:
        die("can't ask for confirmation here — run it in a terminal, or add --yes.")


def main():
    p = argparse.ArgumentParser(prog="ios-kit feedback", add_help=True)
    p.add_argument("kit")
    p.add_argument("app", nargs="?", default=".")
    p.add_argument("--dry-run", action="store_true", help="show what would be sent, change nothing")
    p.add_argument("--yes", action="store_true", help="don't ask before sending")
    p.add_argument("--repo", default=os.environ.get("IOS_KIT_FEEDBACK_REPO"))
    p.add_argument("--local", default=os.environ.get("IOS_KIT_FEEDBACK_DIR"))
    p.add_argument("--with-app-name", action="store_true",
                   help="name the app folder in the issue (off by default: the repo may be public)")
    a = p.parse_args()

    app = os.path.realpath(a.app)
    path = os.path.join(app, "Docs", "KitFeedback.md")
    if not os.path.isfile(path):
        die(f"no {os.path.relpath(path)} here. Record feedback first with /ios-feedback in Claude Code.")
    text = open(path, encoding="utf-8").read()
    lines, entries = parse(text)
    new = [e for e in entries if e["status"] == "new"]
    if not new:
        print(f"Nothing to send: no `new` entries in Docs/KitFeedback.md ({len(entries)} entries in all).")
        return

    app_label = f"app `{os.path.basename(app)}`" if a.with_app_name else "an app"
    kit_ver = kit_version(a.kit)

    if a.local:
        dest = os.path.realpath(os.path.expanduser(a.local))
        where = f"files in {dest}"
    else:
        repo = a.repo or kit_repo(a.kit)
        if not repo:
            die("can't tell the kit's GitHub repo. Use --repo owner/name or --local DIR.")
        if run(["which", "gh"]).returncode != 0:
            die("the GitHub CLI isn't installed (brew install gh), or use --local DIR.")
        if run(["gh", "auth", "status"]).returncode != 0:
            die("the GitHub CLI isn't logged in. Run: gh auth login")
        vis = run(["gh", "repo", "view", repo, "--json", "visibility", "-q", ".visibility"])
        if vis.returncode != 0:
            die(f"can't open the repo {repo}: {vis.stderr.strip()}")
        visibility = vis.stdout.strip().lower()
        where = f"GitHub issues on {repo} ({visibility})"

    print(f"{len(new)} new feedback entr{'y' if len(new) == 1 else 'ies'} → {where}\n")
    for e in new:
        print(f"=== {e['id']}: {title_for(e)}")
        print(body_for(e, app_label, kit_ver))
    if not a.local and visibility == "public":
        print("⚠️  This repo is PUBLIC: anyone can read these issues. Remove client names, code and data first.\n")
    if a.dry_run:
        print("DRY RUN — nothing was sent.")
        return
    if not a.yes and not ask(f"Send {len(new)} to {where}? [y/N] "):
        print("Not sent.")
        return

    if a.local:
        os.makedirs(dest, exist_ok=True)
    else:
        run(["gh", "label", "create", LABEL, "--repo", repo, "--color", "5319E7",
             "--description", "Feedback sent from an app with ios-kit feedback", "--force"])

    sent = 0
    for e in new:
        if a.local:
            stamp = datetime.date.today().isoformat()
            name = f"{stamp}-{os.path.basename(app) if a.with_app_name else 'app'}-{e['id']}.md"
            with open(os.path.join(dest, name), "w", encoding="utf-8") as f:
                f.write(f"# {title_for(e)}\n\n{body_for(e, app_label, kit_ver)}")
            status = "sent local"
            print(f"{e['id']} → {os.path.join(dest, name)}")
        else:
            cmd = ["gh", "issue", "create", "--repo", repo, "--title", title_for(e),
                   "--body-file", "-", "--label", LABEL]
            r = run(cmd, input=body_for(e, app_label, kit_ver))
            if r.returncode != 0:  # label missing or not allowed → try without it
                r = run(cmd[:-2], input=body_for(e, app_label, kit_ver))
            if r.returncode != 0:
                print(f"{e['id']}: not sent — {r.stderr.strip()}", file=sys.stderr)
                continue
            url = r.stdout.strip().splitlines()[-1]
            num = url.rstrip("/").rsplit("/", 1)[-1]
            status = f"sent #{num}"
            print(f"{e['id']} → {url}")
        lines[e["line"]] = f"## {e['id']} · {status} · {e['date']}"
        with open(path, "w", encoding="utf-8") as f:  # save after each, so a failure keeps state
            f.write("\n".join(lines))
        sent += 1
    print(f"\nSent {sent} of {len(new)}. Statuses updated in Docs/KitFeedback.md — commit that file.")
    if sent < len(new):
        sys.exit(1)


if __name__ == "__main__":
    main()
