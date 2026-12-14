#!/usr/bin/env python3
"""Data source for the Claude glass widget. Prints one JSON object.

Reads the OAuth token Claude Code keeps in ~/.claude/.credentials.json and calls
the same usage endpoint `/usage` uses. The token is only sent to api.anthropic.com
and is never printed or logged. Account info comes from ~/.claude.json; context
size comes from the `usage` numbers in the newest Claude Code session log
(message text is never read).
"""

import datetime as dt
import glob
import json
import os
import shutil
import subprocess
import urllib.error
import urllib.request

HOME = os.path.expanduser("~")
CRED = os.path.join(HOME, ".claude/.credentials.json")
CONF = os.path.join(HOME, ".claude.json")
URL = "https://api.anthropic.com/api/oauth/usage"
WEEK = 7 * 86400

LABELS = {
    "session": "Session",
    "weekly_all": "Weekly",
    "weekly_opus": "Opus (week)",
    "weekly_sonnet": "Sonnet (week)",
    "weekly_fable": "Fable (week)",
}


def parse_iso(s):
    try:
        return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))
    except (ValueError, AttributeError, TypeError):
        return None


def secs_until(iso):
    t = parse_iso(iso)
    return max(0, int((t - dt.datetime.now(dt.timezone.utc)).total_seconds())) if t else -1


def human(secs):
    if secs < 0:
        return ""
    d, r = divmod(secs, 86400)
    h, m = divmod(r, 3600)
    m //= 60
    if d:
        return f"{d}d {h}h"
    return f"{h}h {m}m" if h else f"{m}m"


def load_json(path):
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError):
        return {}


def claude_version():
    try:
        out = subprocess.run([shutil.which("claude") or os.path.join(HOME, ".local/bin/claude"), "--version"], capture_output=True, text=True, timeout=5).stdout
        return out.split()[0] if out.strip() else ""
    except (OSError, subprocess.SubprocessError):
        return ""


def context_info():
    """Context size of the newest Claude Code session, from its last assistant usage record."""
    files = glob.glob(os.path.join(HOME, ".claude/projects/*/*.jsonl"))
    if not files:
        return None
    newest = max(files, key=os.path.getmtime)
    try:
        with open(newest, "rb") as fh:
            fh.seek(0, 2)
            fh.seek(max(0, fh.tell() - 2_000_000))  # tail only: logs can be huge
            lines = fh.read().decode("utf-8", "ignore").splitlines()
    except OSError:
        return None
    for line in reversed(lines):
        if '"usage"' not in line:
            continue
        try:
            rec = json.loads(line)
        except ValueError:
            continue
        msg = rec.get("message") or {}
        u = msg.get("usage")
        if rec.get("type") != "assistant" or not u:
            continue
        model = msg.get("model", "")
        used = (u.get("input_tokens", 0) + u.get("cache_read_input_tokens", 0)
                + u.get("cache_creation_input_tokens", 0))
        # shortcut: 1M for current models, 200k for the older ones listed; update when models change.
        # "-4-2" matches the dated Claude 4.0 ids (claude-opus-4-20250514).
        old = ("claude-3", "haiku-4-5", "sonnet-4-5", "opus-4-5", "opus-4-1", "sonnet-4-2", "opus-4-2")
        window = 200_000 if any(o in model for o in old) and "[1m]" not in model else 1_000_000
        return {
            "used": used,
            "window": window,
            "percent": min(100, round(used * 100 / window)),
            "model": model,
        }
    return None


def fail(error, hint="", **extra):
    print(json.dumps({"ok": False, "error": error, "hint": hint, **extra}))
    raise SystemExit(0)


def main():
    conf = load_json(CONF)
    acct = conf.get("oauthAccount") or {}
    cred = (load_json(CRED) or {}).get("claudeAiOauth") or {}
    base = {
        "email": acct.get("emailAddress", ""),
        "plan": (cred.get("subscriptionType") or acct.get("organizationType", "").replace("claude_", "")).title(),
        "version": claude_version(),
        "context": context_info(),
        "updated": dt.datetime.now().strftime("%H:%M"),
    }

    token = cred.get("accessToken")
    if not token:
        fail("Not signed in", "Run claude to sign in.", **base)
    exp = cred.get("expiresAt")
    if exp and exp / 1000 < dt.datetime.now().timestamp():
        fail("Login expired", "Open Claude Code to refresh it.", **base)

    req = urllib.request.Request(URL, headers={
        "Authorization": f"Bearer {token}",
        "anthropic-beta": "oauth-2025-04-20",
        "User-Agent": "claude-usage-widget/1.0",
    })
    try:
        with urllib.request.urlopen(req, timeout=8) as resp:
            p = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        fail("Unauthorized" if e.code == 401 else f"HTTP {e.code}",
             "Open Claude Code to refresh your login." if e.code == 401 else "", **base)
    except (urllib.error.URLError, TimeoutError, ValueError) as e:
        fail("Network error", str(getattr(e, "reason", e)), **base)

    print(json.dumps({"ok": True, **base, **parse(p)}))


def limit(kind, percent, resets_at):
    secs = secs_until(resets_at)
    return {
        "kind": kind,
        "label": LABELS.get(kind, kind.replace("_", " ").title() or "Usage"),
        "percent": round(float(percent or 0)),
        "resets_in": human(secs),
        "hours_left": round(secs / 3600, 1) if secs >= 0 else -1,
        "resets_at_local": (parse_iso(resets_at) or dt.datetime.now()).astimezone().strftime("%a %H:%M"),
    }


def parse(p):
    """Turn the usage API payload into what the widget shows."""
    limits = [limit(l.get("kind", ""), l.get("percent_precise", l.get("percent")), l.get("resets_at", ""))
              for l in p.get("limits") or []]
    if not limits:  # older payloads only have five_hour / seven_day
        limits = [limit(kind, p[key].get("utilization"), p[key].get("resets_at", ""))
                  for key, kind in (("five_hour", "session"), ("seven_day", "weekly_all")) if p.get(key)]

    session = next((l for l in limits if l["kind"] == "session"), None)
    weekly = next((l for l in limits if l["kind"] == "weekly_all"), None)
    # Anything model-scoped (Fable, Opus, Sonnet...) shows as its own row.
    models = [l for l in limits if l not in (session, weekly)]
    fable = next((l for l in models if "fable" in l["kind"]), None)

    # Pace: weekly % used vs % of the week elapsed. >0 means burning faster than even.
    pace = None
    if weekly and weekly["hours_left"] >= 0:
        elapsed = 100 * (1 - weekly["hours_left"] * 3600 / WEEK)
        pace = round(weekly["percent"] - elapsed)

    breakdown = [{"name": r.get("display_name", ""), "percent": r.get("percent_of_limit", 0)}
                 for r in ((p.get("seven_day_breakdown") or {}).get("rows") or []) if r.get("percent_of_limit")]

    return {
        "session": session, "weekly": weekly, "fable": fable,
        "models": [m for m in models if m is not fable],
        "pace": pace,
        "breakdown": breakdown,
        "meter": p.get("meter") or {"warning": 75, "critical": 90},
    }


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception as e:  # never crash the widget
        print(json.dumps({"ok": False, "error": str(e)}))
