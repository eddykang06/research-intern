#!/usr/bin/env python3
"""sync.py [--no-fetch] [--print]

Rebuilds research/dashboard/: one markdown file per direction, holding the
agent's experiment note with live heartbeat fields added to its frontmatter.
Obsidian (dashboard.base) or any markdown viewer shows them as a table.
--print also prints a status table to the terminal.

Reads everything with `git show` against remote refs, so no branch is checked
out, and it runs the same on a laptop (Windows, macOS, Linux) or a cluster.
Schedule it every few minutes on the machine that holds your notes.
"""
import json
import os
import re
import shlex
import subprocess
import sys
from datetime import datetime, timezone


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True, encoding="utf-8",
                          creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))


def show(ref, path):
    r = git("show", f"{ref}:{path}")
    return r.stdout if r.returncode == 0 else None


def config(root):
    """KEY=value lines of research/ri.conf (shell syntax, simple values only)."""
    conf = {}
    with open(os.path.join(root, "research", "ri.conf"), encoding="utf-8") as fh:
        for line in fh:
            m = re.match(r"\s*([A-Z_]+)=(.*)", line)
            if m:
                words = shlex.split(m.group(2), comments=True)
                conf[m.group(1)] = words[0] if words else ""
    return conf


def split_fm(text):
    if text and text.startswith("---"):
        end = text.find("\n---", 3)
        if end != -1:
            return text[3:end].strip("\n"), text[end + 4:].lstrip("\n")
    return "", (text or "")


def fm_get(fm, key):
    m = re.search(rf"^{key}\s*:\s*(.*)$", fm, re.M)
    return m.group(1).strip().strip("\"'") if m else ""


def age_min(iso):
    try:
        t = datetime.fromisoformat(iso.replace("Z", "+00:00"))
    except (AttributeError, ValueError):
        return None
    return int((datetime.now(timezone.utc) - t).total_seconds() // 60)


def yaml_scalar(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if v is None or v == "":
        return '""'
    s = str(v)
    return s if re.fullmatch(r"[\w./:+-]+", s) else json.dumps(s)


def build(slug, prefix):
    note = show(f"origin/{prefix}{slug}", f"research/experiments/{slug}/README.md")
    if note is None:
        note = f"---\nslug: {slug}\nstatus: unknown\n---\n\n# {slug}\n\nNo note on this branch yet.\n"
    fm_raw, body = split_fm(note)

    hb = {}
    raw = show(f"refs/heartbeat/{slug}", f"{slug}.json")
    if raw:
        try:
            hb = json.loads(raw)
        except json.JSONDecodeError:
            pass

    beat = age_min(hb.get("beat_at"))
    live = {
        "beat_age_min": beat if beat is not None else 99999,
        "beat_at": hb.get("beat_at", ""),
        "stale": beat is None or beat > 30,
        "cluster": hb.get("cluster", ""),
        "n_jobs": hb.get("n_jobs", 0),
        "unpushed": hb.get("unpushed", 0),
        "head": hb.get("head", ""),
        "head_msg": hb.get("head_msg", ""),
        "host": hb.get("host", ""),
        "synced_at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    keep = [l for l in fm_raw.splitlines() if not re.match(r"^(" + "|".join(live) + r")\s*:", l.strip())]
    fm = "\n".join(keep + [f"{k}: {yaml_scalar(v)}" for k, v in live.items()])

    parts = [f"---\n{fm}\n---\n"]
    jobs = (hb.get("jobs") or "").strip()
    if jobs:
        parts.append(f"## Live\n\nQueue: {live['n_jobs']} job(s)\n\n```\n{jobs}\n```\n")
    parts.append(body)
    return "\n".join(parts), {"slug": slug, "status": fm_get(fm_raw, "status"), **live}


def main():
    args = sys.argv[1:]
    root = git("rev-parse", "--show-toplevel").stdout.strip() or sys.exit("not inside a git repository")
    prefix = config(root).get("BRANCH_PREFIX", "agent/")
    if "--no-fetch" not in args:
        git("fetch", "--prune", "--quiet", "origin")
        git("fetch", "--prune", "--quiet", "origin", "+refs/heartbeat/*:refs/heartbeat/*")

    refs = git("for-each-ref", "--format=%(refname:short)", f"refs/remotes/origin/{prefix}").stdout
    slugs = sorted(l.strip()[len(f"origin/{prefix}"):] for l in refs.splitlines() if l.strip())
    out = os.path.join(root, "research", "dashboard")
    os.makedirs(out, exist_ok=True)
    for f in os.listdir(out):
        if f.endswith(".md") and f[:-3] not in slugs:
            os.remove(os.path.join(out, f))
    rows = []
    for s in slugs:
        text, row = build(s, prefix)
        rows.append(row)
        with open(os.path.join(out, f"{s}.md"), "w", encoding="utf-8") as fh:
            fh.write(text)

    if "--print" in args:
        print(f"{'direction':24} {'status':10} {'cluster':10} {'beat':>6} {'jobs':>4} {'unpushed':>8}  last commit")
        for r in rows:
            beat = "-" if r["beat_age_min"] == 99999 else f"{r['beat_age_min']}m"
            print(f"{r['slug']:24} {r['status']:10} {r['cluster']:10} {beat:>6} {r['n_jobs']:>4} "
                  f"{r['unpushed']:>8}  {r['head_msg'][:50]}")
    else:
        print(f"{datetime.now():%H:%M:%S}  synced {len(slugs)} direction(s) -> {out}")


if __name__ == "__main__":
    main()
