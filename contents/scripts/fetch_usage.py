#!/usr/bin/env python3
"""Collect AI usage limits & burn-rate metrics for KDE Plasma AI Quota Monitor.

Providers:
  - agy    : Antigravity CLI (`agy usage --json`)
  - codex  : Codex CLI JSON-RPC (`codex app-server --stdio` -> account/rateLimits/read)
  - claude : Claude Code OAuth credentials (~/.claude/.credentials.json -> /api/oauth/usage)

Outputs a single normalized JSON document on stdout and maintains a lightweight
local sample history in ~/.cache/org.plasma2000.aiquota/history.json for live
burn-rate (%/hr), pace ratio, ETA-to-limit, and sparkline plotting.
"""

from __future__ import annotations

import argparse
import concurrent.futures
import json
import os
import select
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

CACHE_DIR = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "org.plasma2000.aiquota"
HISTORY_FILE = CACHE_DIR / "history.json"
CLAUDE_CACHE_FILE = CACHE_DIR / "claude_cache.json"

MAX_HISTORY_AGE_SEC = 7 * 86400
MAX_POINTS_PER_BUCKET = 240
SPARKLINE_POINTS = 24
CLAUDE_MIN_POLL_SEC = 120
CLAUDE_429_COOLDOWN_SEC = 300


def _now_ts() -> float:
    return time.time()


def _parse_iso_to_ts(value: str | None) -> float | None:
    if not value:
        return None
    try:
        s = value.strip()
        if s.endswith("Z"):
            s = s[:-1] + "+00:00"
        return datetime.fromisoformat(s).timestamp()
    except Exception:
        return None


def _ts_to_iso(ts: float | None) -> str | None:
    if ts is None:
        return None
    return datetime.fromtimestamp(ts, tz=timezone.utc).isoformat().replace("+00:00", "Z")


def _format_duration(seconds: float | None) -> str:
    if seconds is None:
        return "—"
    sec = int(max(0, round(seconds)))
    if sec < 60:
        return "<1m"
    mins = sec // 60
    hours = mins // 60
    days = hours // 24
    rem_hours = hours % 24
    rem_mins = mins % 60
    if days > 0:
        return f"{days}d {rem_hours}h" if rem_hours else f"{days}d"
    if hours > 0:
        return f"{hours}h {rem_mins}m" if rem_mins else f"{hours}h"
    return f"{rem_mins}m"


def _load_json(path: Path) -> dict[str, Any]:
    try:
        if path.exists():
            return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        pass
    return {}


def _save_json(path: Path, data: dict[str, Any]) -> None:
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        tmp = path.with_suffix(".tmp")
        tmp.write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
        tmp.replace(path)
    except Exception:
        pass


# ---------------------------------------------------------------------------
# Provider 1: Antigravity (`agy usage --json`)
# ---------------------------------------------------------------------------

def fetch_agy(include_third_party: bool = True) -> dict[str, Any]:
    binary = shutil.which("agy")
    if not binary:
        return {
            "id": "agy",
            "name": "Antigravity",
            "shortName": "AGY",
            "status": "not_installed",
            "message": "agy CLI not found in PATH",
            "plan": "",
            "buckets": [],
        }

    try:
        proc = subprocess.run(
            [binary, "usage", "--json"],
            capture_output=True,
            text=True,
            timeout=15,
            check=False,
        )
    except subprocess.TimeoutExpired:
        return {
            "id": "agy",
            "name": "Antigravity",
            "shortName": "AGY",
            "status": "error",
            "message": "Timed out running agy usage",
            "plan": "",
            "buckets": [],
        }
    except Exception as exc:
        return {
            "id": "agy",
            "name": "Antigravity",
            "shortName": "AGY",
            "status": "error",
            "message": f"Failed to run agy: {exc}",
            "plan": "",
            "buckets": [],
        }

    raw_out = (proc.stdout or "").strip()
    if not raw_out:
        err = (proc.stderr or "").strip().splitlines()
        return {
            "id": "agy",
            "name": "Antigravity",
            "shortName": "AGY",
            "status": "error",
            "message": err[-1] if err else f"agy exited with code {proc.returncode}",
            "plan": "",
            "buckets": [],
        }

    try:
        # Handle any spinner or extra lines before the JSON object
        start_idx = raw_out.find("{")
        payload = json.loads(raw_out[start_idx:] if start_idx >= 0 else raw_out)
    except Exception as exc:
        return {
            "id": "agy",
            "name": "Antigravity",
            "shortName": "AGY",
            "status": "error",
            "message": f"Invalid JSON from agy usage: {exc}",
            "plan": "",
            "buckets": [],
        }

    if payload.get("status") != "SUCCESS":
        return {
            "id": "agy",
            "name": "Antigravity",
            "shortName": "AGY",
            "status": "error",
            "message": str(payload.get("response") or payload.get("status") or "agy usage failed"),
            "plan": "",
            "buckets": [],
        }

    groups = payload.get("command", {}).get("data", {}).get("groups", [])
    buckets: list[dict[str, Any]] = []

    for group in groups:
        g_name = str(group.get("name") or "")
        is_gemini = "gemini" in g_name.lower()
        if not is_gemini and not include_third_party:
            continue
        short_group = "Gemini" if is_gemini else "Claude/GPT"
        for b in group.get("buckets", []):
            window = str(b.get("window") or "")
            window_sec = 5 * 3600 if window == "5h" else 7 * 86400
            win_label = "5h" if window == "5h" else "7d"
            rem_frac = b.get("remaining_fraction")
            if rem_frac is None:
                continue
            rem_pct = max(0.0, min(100.0, float(rem_frac) * 100.0))
            used_pct = max(0.0, min(100.0, 100.0 - rem_pct))
            reset_ts = _parse_iso_to_ts(b.get("reset_time"))
            bid = f"agy:{b.get('id') or (short_group.lower() + '-' + win_label)}"
            buckets.append(
                {
                    "id": bid,
                    "group": short_group,
                    "label": f"{short_group} {win_label}",
                    "windowLabel": win_label,
                    "windowSec": window_sec,
                    "usedPct": round(used_pct, 2),
                    "remainingPct": round(rem_pct, 2),
                    "resetsAt": _ts_to_iso(reset_ts),
                    "resetsAtTs": reset_ts,
                    "priority": 0 if (is_gemini and win_label == "5h") else (1 if is_gemini else 2),
                }
            )

    # Sort: Gemini 5h, Gemini 7d, Claude/GPT 5h, Claude/GPT 7d
    buckets.sort(key=lambda x: (0 if x["group"] == "Gemini" else 1, x["windowSec"]))
    return {
        "id": "agy",
        "name": "Antigravity",
        "shortName": "AGY",
        "status": "ok",
        "message": "",
        "plan": "CLI",
        "buckets": buckets,
    }


# ---------------------------------------------------------------------------
# Provider 2: Codex (`codex app-server --stdio` -> account/rateLimits/read)
# ---------------------------------------------------------------------------

def fetch_codex() -> dict[str, Any]:
    binary = shutil.which("codex")
    if not binary:
        return {
            "id": "codex",
            "name": "Codex",
            "shortName": "CDX",
            "status": "not_installed",
            "message": "codex CLI not found in PATH",
            "plan": "",
            "buckets": [],
        }

    proc: subprocess.Popen[str] | None = None
    try:
        proc = subprocess.Popen(
            [binary, "app-server", "--stdio"],
            stdin=subprocess.PIPE,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        assert proc.stdin is not None and proc.stdout is not None
        reqs = [
            {
                "jsonrpc": "2.0",
                "id": 1,
                "method": "initialize",
                "params": {"clientInfo": {"name": "plasma2000-aiquota", "version": "0.1.0"}},
            },
            {"jsonrpc": "2.0", "method": "initialized"},
            {"jsonrpc": "2.0", "id": 2, "method": "account/rateLimits/read"},
        ]
        for req in reqs:
            proc.stdin.write(json.dumps(req) + "\n")
        proc.stdin.flush()

        resp_msg: dict[str, Any] | None = None
        deadline = time.time() + 12.0
        while time.time() < deadline:
            ready, _, _ = select.select([proc.stdout], [], [], 0.25)
            if not ready:
                if proc.poll() is not None:
                    break
                continue
            line = proc.stdout.readline()
            if not line:
                break
            line = line.strip()
            if not line.startswith("{"):
                continue
            try:
                msg = json.loads(line)
            except Exception:
                continue
            if msg.get("id") == 2:
                resp_msg = msg
                break
    except Exception as exc:
        return {
            "id": "codex",
            "name": "Codex",
            "shortName": "CDX",
            "status": "error",
            "message": f"Codex app-server error: {exc}",
            "plan": "",
            "buckets": [],
        }
    finally:
        if proc is not None:
            try:
                proc.terminate()
                proc.wait(timeout=2)
            except Exception:
                try:
                    proc.kill()
                except Exception:
                    pass

    if resp_msg is None:
        return {
            "id": "codex",
            "name": "Codex",
            "shortName": "CDX",
            "status": "error",
            "message": "No response from codex app-server",
            "plan": "",
            "buckets": [],
        }

    if "error" in resp_msg:
        err = resp_msg["error"]
        msg_txt = err.get("message", str(err)) if isinstance(err, dict) else str(err)
        low = msg_txt.lower()
        status = "unauthenticated" if ("auth" in low or "login" in low or "sign" in low) else "error"
        return {
            "id": "codex",
            "name": "Codex",
            "shortName": "CDX",
            "status": status,
            "message": msg_txt,
            "plan": "",
            "buckets": [],
        }

    result = resp_msg.get("result") or {}
    rl_map = result.get("rateLimitsByLimitId") or {}
    primary_rl = result.get("rateLimits")
    if not rl_map and primary_rl:
        rl_map = {primary_rl.get("limitId") or "codex": primary_rl}

    plan_type = ""
    buckets: list[dict[str, Any]] = []
    seen_ids: set[str] = set()

    for limit_id, rl in rl_map.items():
        if not isinstance(rl, dict):
            continue
        if not plan_type and rl.get("planType"):
            plan_type = str(rl["planType"]).capitalize()
        prefix = "" if limit_id == "codex" else f"{rl.get('limitName') or limit_id} "
        for slot_key in ("primary", "secondary"):
            slot = rl.get(slot_key)
            if not isinstance(slot, dict) or slot.get("usedPercent") is None:
                continue
            mins = int(slot.get("windowDurationMins") or (300 if slot_key == "primary" else 10080))
            window_sec = mins * 60
            if mins >= 1440:
                days = round(mins / 1440)
                win_label = f"{days}d"
            else:
                hrs = round(mins / 60)
                win_label = f"{hrs}h"
            used_pct = max(0.0, min(100.0, float(slot["usedPercent"])))
            rem_pct = max(0.0, min(100.0, 100.0 - used_pct))
            resets_at_val = slot.get("resetsAt")
            reset_ts = float(resets_at_val) if resets_at_val is not None else None
            bid = f"codex:{limit_id}:{slot_key}"
            if bid in seen_ids:
                continue
            seen_ids.add(bid)
            buckets.append(
                {
                    "id": bid,
                    "group": (rl.get("limitName") or "Codex") if limit_id != "codex" else "Codex",
                    "label": f"{prefix}{win_label} Limit".strip(),
                    "windowLabel": win_label,
                    "windowSec": window_sec,
                    "usedPct": round(used_pct, 2),
                    "remainingPct": round(rem_pct, 2),
                    "resetsAt": _ts_to_iso(reset_ts),
                    "resetsAtTs": reset_ts,
                    "priority": 0 if slot_key == "primary" else 1,
                }
            )

    buckets.sort(key=lambda x: (x["priority"], x["windowSec"]))
    return {
        "id": "codex",
        "name": "Codex",
        "shortName": "CDX",
        "status": "ok" if buckets else "error",
        "message": "" if buckets else "No rate-limit windows returned",
        "plan": plan_type,
        "buckets": buckets,
    }


# ---------------------------------------------------------------------------
# Provider 3: Claude Code (~/.claude/.credentials.json -> /api/oauth/usage)
# ---------------------------------------------------------------------------

def _detect_claude_version() -> str:
    binary = shutil.which("claude")
    if not binary:
        return "2.1.0"
    try:
        out = subprocess.check_output([binary, "--version"], text=True, timeout=3, stderr=subprocess.DEVNULL).strip()
        return out.split()[0] if out else "2.1.0"
    except Exception:
        return "2.1.0"


def _find_claude_credentials() -> dict[str, Any] | None:
    cfg_dir = Path(os.environ.get("CLAUDE_CONFIG_DIR", Path.home() / ".claude"))
    for fname in (".credentials.json", "credentials.json"):
        p = cfg_dir / fname
        if p.exists():
            try:
                data = json.loads(p.read_text(encoding="utf-8"))
                if isinstance(data, dict):
                    return data
            except Exception:
                pass
    return None


def _build_claude_buckets(raw: dict[str, Any]) -> list[dict[str, Any]]:
    specs = [
        ("five_hour", "5h Limit", "5h", 5 * 3600, 0),
        ("seven_day", "7d All Models", "7d", 7 * 86400, 1),
        ("seven_day_sonnet", "7d Sonnet", "7d", 7 * 86400, 2),
        ("seven_day_opus", "7d Opus", "7d", 7 * 86400, 3),
    ]
    buckets: list[dict[str, Any]] = []
    for key, label, win_label, win_sec, prio in specs:
        entry = raw.get(key)
        if not isinstance(entry, dict) or entry.get("utilization") is None:
            continue
        used_pct = max(0.0, min(100.0, float(entry["utilization"])))
        rem_pct = max(0.0, min(100.0, 100.0 - used_pct))
        reset_ts = _parse_iso_to_ts(entry.get("resets_at"))
        buckets.append(
            {
                "id": f"claude:{key}",
                "group": "Claude",
                "label": label,
                "windowLabel": win_label,
                "windowSec": win_sec,
                "usedPct": round(used_pct, 2),
                "remainingPct": round(rem_pct, 2),
                "resetsAt": _ts_to_iso(reset_ts),
                "resetsAtTs": reset_ts,
                "priority": prio,
            }
        )
    return buckets


def fetch_claude(force: bool = False) -> dict[str, Any]:
    binary = shutil.which("claude")
    creds = _find_claude_credentials()

    if not creds:
        if not binary:
            return {
                "id": "claude",
                "name": "Claude Code",
                "shortName": "CLD",
                "status": "not_installed",
                "message": "claude CLI not installed",
                "plan": "",
                "buckets": [],
            }
        return {
            "id": "claude",
            "name": "Claude Code",
            "shortName": "CLD",
            "status": "unauthenticated",
            "message": "Not signed in — run 'claude auth login'",
            "plan": "",
            "buckets": [],
        }

    oauth = creds.get("claudeAiOauth") or {}
    access_token = oauth.get("accessToken")
    refresh_token = oauth.get("refreshToken")
    sub_type = str(oauth.get("subscriptionType") or oauth.get("rateLimitTier") or "").strip()
    plan_label = sub_type.replace("_", " ").title() if sub_type else "OAuth"

    if not access_token:
        if refresh_token:
            return {
                "id": "claude",
                "name": "Claude Code",
                "shortName": "CLD",
                "status": "needs_launch",
                "message": "Connected — launch claude to refresh session",
                "plan": plan_label,
                "buckets": [],
            }
        return {
            "id": "claude",
            "name": "Claude Code",
            "shortName": "CLD",
            "status": "unauthenticated",
            "message": "Not signed in — run 'claude auth login'",
            "plan": "",
            "buckets": [],
        }

    expires_at = oauth.get("expiresAt")
    if isinstance(expires_at, (int, float)):
        exp_sec = expires_at / 1000.0 if expires_at > 1e12 else float(expires_at)
        if exp_sec < _now_ts():
            return {
                "id": "claude",
                "name": "Claude Code",
                "shortName": "CLD",
                "status": "needs_launch",
                "message": "Connected — launch claude to refresh session",
                "plan": plan_label,
                "buckets": [],
            }

    now = _now_ts()
    cache = _load_json(CLAUDE_CACHE_FILE)
    cached_payload = cache.get("payload")
    cached_ts = float(cache.get("ts") or 0.0)
    cooldown_until = float(cache.get("cooldownUntil") or 0.0)

    # Respect 429 cooldown or conservative polling cache to prevent 429 loops
    if cached_payload and not force:
        if now < cooldown_until or (now - cached_ts) < CLAUDE_MIN_POLL_SEC:
            note = "Rate-limited (showing cached)" if now < cooldown_until else ""
            return {
                "id": "claude",
                "name": "Claude Code",
                "shortName": "CLD",
                "status": "ok",
                "message": note,
                "plan": plan_label,
                "buckets": _build_claude_buckets(cached_payload),
            }

    if now < cooldown_until and not cached_payload:
        wait_str = _format_duration(cooldown_until - now)
        return {
            "id": "claude",
            "name": "Claude Code",
            "shortName": "CLD",
            "status": "error",
            "message": f"Rate-limited by API (retrying in {wait_str})",
            "plan": plan_label,
            "buckets": [],
        }

    req = urllib.request.Request(
        "https://api.anthropic.com/api/oauth/usage",
        headers={
            "Authorization": f"Bearer {access_token}",
            "anthropic-beta": "oauth-2025-04-20",
            "User-Agent": f"claude-code/{_detect_claude_version()}",
            "Content-Type": "application/json",
            "Accept": "application/json",
        },
        method="GET",
    )

    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            raw = json.loads(resp.read().decode("utf-8"))
        _save_json(CLAUDE_CACHE_FILE, {"ts": now, "cooldownUntil": 0, "payload": raw})
        return {
            "id": "claude",
            "name": "Claude Code",
            "shortName": "CLD",
            "status": "ok",
            "message": "",
            "plan": plan_label,
            "buckets": _build_claude_buckets(raw),
        }
    except urllib.error.HTTPError as exc:
        if exc.code == 429:
            retry_after = exc.headers.get("Retry-After") if exc.headers else None
            try:
                delay = max(CLAUDE_429_COOLDOWN_SEC, float(retry_after)) if retry_after else CLAUDE_429_COOLDOWN_SEC
            except Exception:
                delay = CLAUDE_429_COOLDOWN_SEC
            cache["cooldownUntil"] = now + delay
            _save_json(CLAUDE_CACHE_FILE, cache)
            if cached_payload:
                return {
                    "id": "claude",
                    "name": "Claude Code",
                    "shortName": "CLD",
                    "status": "ok",
                    "message": "Rate-limited (cached)",
                    "plan": plan_label,
                    "buckets": _build_claude_buckets(cached_payload),
                }
            return {
                "id": "claude",
                "name": "Claude Code",
                "shortName": "CLD",
                "status": "error",
                "message": f"HTTP 429 rate-limited (cooldown {_format_duration(delay)})",
                "plan": plan_label,
                "buckets": [],
            }
        if exc.code in (401, 403):
            if exc.code == 401 and refresh_token:
                return {
                    "id": "claude",
                    "name": "Claude Code",
                    "shortName": "CLD",
                    "status": "needs_launch",
                    "message": "Connected — launch claude to refresh session (HTTP 401)",
                    "plan": plan_label,
                    "buckets": [],
                }
            return {
                "id": "claude",
                "name": "Claude Code",
                "shortName": "CLD",
                "status": "unauthenticated",
                "message": f"Auth expired (HTTP {exc.code}) — run 'claude auth login'",
                "plan": plan_label,
                "buckets": [],
            }
        return {
            "id": "claude",
            "name": "Claude Code",
            "shortName": "CLD",
            "status": "error",
            "message": f"HTTP {exc.code} from Anthropic usage API",
            "plan": plan_label,
            "buckets": [],
        }
    except Exception as exc:
        if cached_payload:
            return {
                "id": "claude",
                "name": "Claude Code",
                "shortName": "CLD",
                "status": "ok",
                "message": "Offline (showing cached)",
                "plan": plan_label,
                "buckets": _build_claude_buckets(cached_payload),
            }
        return {
            "id": "claude",
            "name": "Claude Code",
            "shortName": "CLD",
            "status": "error",
            "message": f"Network error: {exc}",
            "plan": plan_label,
            "buckets": [],
        }


# ---------------------------------------------------------------------------
# Burn-Rate, Pace Ratio, ETA-to-Limit & Sparkline Engine
# ---------------------------------------------------------------------------

def enrich_with_pace_and_history(providers: list[dict[str, Any]], now: float) -> None:
    history = _load_json(HISTORY_FILE)
    hist_buckets: dict[str, list[dict[str, Any]]] = history.get("buckets", {})
    if not isinstance(hist_buckets, dict):
        hist_buckets = {}

    for prov in providers:
        prov_worst = "ok"
        prov_max_used = 0.0
        prov_primary_used = None
        prov_primary_pace = None
        prov_primary_eta = None

        for b in prov.get("buckets", []):
            bid = b["id"]
            used_pct = float(b["usedPct"])
            rem_pct = float(b["remainingPct"])
            window_sec = float(b["windowSec"])
            reset_ts = b.get("resetsAtTs")

            # Time remaining & elapsed fraction of the window
            if reset_ts is not None:
                resets_in_sec = max(0.0, reset_ts - now)
                elapsed_sec = max(0.0, min(window_sec, window_sec - resets_in_sec))
                elapsed_pct = (elapsed_sec / window_sec) * 100.0 if window_sec > 0 else 0.0
            else:
                resets_in_sec = None
                elapsed_sec = 0.0
                elapsed_pct = 0.0

            # Append sample & prune history for this bucket
            samples = hist_buckets.get(bid, [])
            if not isinstance(samples, list):
                samples = []
            samples = [
                s for s in samples
                if isinstance(s, dict) and (now - float(s.get("ts", 0))) <= MAX_HISTORY_AGE_SEC
            ]
            # Avoid duplicate points within 15 seconds
            if not samples or (now - float(samples[-1].get("ts", 0))) >= 15.0:
                samples.append({
                    "ts": round(now, 1),
                    "u": round(used_pct, 2),
                    "r": round(reset_ts, 1) if reset_ts is not None else None,
                })
            if len(samples) > MAX_POINTS_PER_BUCKET:
                samples = samples[-MAX_POINTS_PER_BUCKET:]
            hist_buckets[bid] = samples

            # Window-average pace ratio: used% / elapsed%
            pace_ratio: float | None = None
            window_burn_per_hr: float | None = None
            if elapsed_pct >= 1.5 and used_pct > 0.0:
                pace_ratio = used_pct / elapsed_pct
                window_burn_per_hr = used_pct / (elapsed_sec / 3600.0)

            # Recent active burn rate from local sample history (within same reset cycle)
            recent_burn_per_hr: float | None = None
            lookback_sec = 3600.0 if window_sec <= 6 * 3600 else 12 * 3600.0
            min_span_sec = 120.0
            same_cycle = []
            for s in samples:
                s_ts = float(s.get("ts", 0))
                if (now - s_ts) > lookback_sec:
                    continue
                s_r = s.get("r")
                # Ignore points from an earlier reset window (>5 min shift in resetsAt)
                if reset_ts is not None and s_r is not None and abs(float(s_r) - reset_ts) > 300.0:
                    continue
                same_cycle.append(s)

            if len(same_cycle) >= 2:
                oldest = same_cycle[0]
                dt = now - float(oldest["ts"])
                du = used_pct - float(oldest["u"])
                if dt >= min_span_sec and du >= 0.0:
                    recent_burn_per_hr = du / (dt / 3600.0)

            # Decide effective burn rate for ETA projection
            effective_burn_per_hr: float | None = None
            burn_source = "none"
            if recent_burn_per_hr is not None and recent_burn_per_hr >= 0.25:
                effective_burn_per_hr = recent_burn_per_hr
                burn_source = "recent"
            elif window_burn_per_hr is not None and window_burn_per_hr >= 0.05:
                effective_burn_per_hr = window_burn_per_hr
                burn_source = "window"

            eta_sec: float | None = None
            will_hit_limit = False
            if used_pct >= 100.0:
                eta_sec = 0.0
                will_hit_limit = True
            elif effective_burn_per_hr is not None and effective_burn_per_hr > 0.0:
                eta_sec = (rem_pct / effective_burn_per_hr) * 3600.0
                if resets_in_sec is not None:
                    will_hit_limit = eta_sec < resets_in_sec
                else:
                    will_hit_limit = eta_sec < window_sec

            # Human-readable pace & ETA summary
            if used_pct >= 100.0:
                eta_text = "Limit reached"
                pace_text = "Exhausted"
            elif used_pct <= 0.1 and reset_ts is None:
                eta_text = "Idle"
                pace_text = "Unused"
            elif will_hit_limit and eta_sec is not None:
                eta_text = f"Limit in ~{_format_duration(eta_sec)}"
                if burn_source == "recent" and recent_burn_per_hr is not None:
                    pace_text = f"+{recent_burn_per_hr:.1f}%/hr"
                elif pace_ratio is not None:
                    pace_text = f"{pace_ratio:.1f}x pace"
                else:
                    pace_text = "Fast"
            else:
                if burn_source == "recent" and recent_burn_per_hr is not None and resets_in_sec is not None:
                    proj_end = min(999.0, used_pct + recent_burn_per_hr * (resets_in_sec / 3600.0))
                    pace_text = f"+{recent_burn_per_hr:.1f}%/hr"
                    eta_text = f"Safe (~{round(proj_end)}% at reset)" if proj_end < 100 else "At pace"
                elif pace_ratio is not None:
                    proj_end = min(999.0, pace_ratio * 100.0)
                    pace_text = f"{pace_ratio:.2f}x pace" if pace_ratio < 10 else f"{pace_ratio:.1f}x pace"
                    eta_text = f"Safe (~{round(proj_end)}% at reset)" if proj_end < 100 else "At pace"
                elif recent_burn_per_hr is not None and recent_burn_per_hr > 0:
                    pace_text = f"+{recent_burn_per_hr:.1f}%/hr"
                    eta_text = "Safe"
                else:
                    pace_text = "Idle"
                    eta_text = "Safe"

            # Severity calculation
            severity = "ok"
            if used_pct >= 90.0 or (will_hit_limit and eta_sec is not None and eta_sec < 3600.0):
                severity = "crit"
            elif used_pct >= 75.0 or (will_hit_limit and (pace_ratio or 0.0) >= 1.25):
                severity = "warn"

            # Sparkline values (last N points)
            spark = [round(float(s.get("u", 0.0)), 1) for s in samples[-SPARKLINE_POINTS:]]

            b["elapsedPct"] = round(elapsed_pct, 1)
            b["resetsInSec"] = round(resets_in_sec) if resets_in_sec is not None else None
            b["resetsInText"] = _format_duration(resets_in_sec)
            b["paceRatio"] = round(pace_ratio, 2) if pace_ratio is not None else None
            b["burnPctPerHour"] = round(effective_burn_per_hr, 2) if effective_burn_per_hr is not None else None
            b["recentBurnPctPerHour"] = round(recent_burn_per_hr, 2) if recent_burn_per_hr is not None else None
            b["burnSource"] = burn_source
            b["etaSec"] = round(eta_sec) if eta_sec is not None else None
            b["etaText"] = eta_text
            b["paceText"] = pace_text
            b["willHitLimit"] = will_hit_limit
            b["severity"] = severity
            b["sparkline"] = spark
            b.pop("resetsAtTs", None)

            if severity == "crit":
                prov_worst = "crit"
            elif severity == "warn" and prov_worst != "crit":
                prov_worst = "warn"

            if used_pct >= prov_max_used:
                prov_max_used = used_pct
            if prov_primary_used is None:
                prov_primary_used = used_pct
                prov_primary_pace = pace_text
                prov_primary_eta = eta_text

        prov["severity"] = prov_worst
        prov["maxUsedPct"] = round(prov_max_used, 1)
        prov["summaryUsedPct"] = round(prov_primary_used, 1) if prov_primary_used is not None else 0.0
        prov["summaryPace"] = prov_primary_pace or ""
        prov["summaryEta"] = prov_primary_eta or ""

    _save_json(HISTORY_FILE, {"updatedAt": round(now, 1), "buckets": hist_buckets})


def main() -> int:
    parser = argparse.ArgumentParser(description="Fetch AI usage limits and burn rates.")
    parser.add_argument("--providers", default="agy,codex,claude", help="Comma-separated providers")
    parser.add_argument("--include-agy-3p", action="store_true", default=True)
    parser.add_argument("--no-agy-3p", action="store_false", dest="include_agy_3p")
    parser.add_argument("--force", action="store_true", help="Bypass per-provider response cache")
    args = parser.parse_args()

    wanted = [p.strip().lower() for p in args.providers.split(",") if p.strip()]
    now = _now_ts()

    tasks: dict[str, Any] = {}
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        if "agy" in wanted:
            tasks["agy"] = pool.submit(fetch_agy, args.include_agy_3p)
        if "codex" in wanted:
            tasks["codex"] = pool.submit(fetch_codex)
        if "claude" in wanted:
            tasks["claude"] = pool.submit(fetch_claude, args.force)

        results_map: dict[str, dict[str, Any]] = {}
        for key, fut in tasks.items():
            try:
                results_map[key] = fut.result(timeout=20)
            except Exception as exc:
                results_map[key] = {
                    "id": key,
                    "name": key.capitalize(),
                    "shortName": key[:3].upper(),
                    "status": "error",
                    "message": str(exc),
                    "plan": "",
                    "buckets": [],
                }

    ordered_providers = [results_map[k] for k in wanted if k in results_map]
    enrich_with_pace_and_history(ordered_providers, now)

    overall_severity = "ok"
    worst_bucket: dict[str, Any] | None = None
    for p in ordered_providers:
        if p.get("severity") == "crit":
            overall_severity = "crit"
        elif p.get("severity") == "warn" and overall_severity != "crit":
            overall_severity = "warn"
        for b in p.get("buckets", []):
            if worst_bucket is None or float(b["usedPct"]) > float(worst_bucket["usedPct"]):
                worst_bucket = {
                    "provider": p["shortName"],
                    "label": b["label"],
                    "usedPct": b["usedPct"],
                    "etaText": b["etaText"],
                    "severity": b["severity"],
                }

    output = {
        "updatedAt": _ts_to_iso(now),
        "updatedLocal": datetime.now().strftime("%H:%M"),
        "severity": overall_severity,
        "worstBucket": worst_bucket,
        "providers": ordered_providers,
    }
    print(json.dumps(output, separators=(",", ":")))
    return 0


if __name__ == "__main__":
    sys.exit(main())
