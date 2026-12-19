# Plasma2000 AI Quota Monitor Contributor & Agent Guide

This repository contains the standalone KDE Plasma 6 **AI Quota Monitor** plasmoid (`org.plasma2000.aiquota`) with QML UI in `contents/ui/` and the provider collector in `contents/scripts/fetch_usage.py`.

## Plasma 6 Runtime & `plasmashell` Hygiene

This widget runs inside the long-lived `plasmashell` process (often pinned in the taskbar):

- **Stable `Plasma5Support.DataSource` (`executable`) source names:** Never append monotonic counters (`#run=`, `#cli=`, `#seq=`) to `connectSource(cmd)`. `DataSource` retains every unique `sourceName` permanently in a `QQmlPropertyMap` even after `disconnectSource()`. Reconnecting the exact same command string re-runs it cleanly.
- **In-flight guards + bounded `timeout`:** Always guard `connectSource(cmd)` with `connectedSources.indexOf(cmd) === -1` (or `connectedSources.length > 0`) and wrap `python3` collector calls with `timeout -k 2 30` so stalled network calls across sleep/resume cannot wedge polling or spawn overlapping processes.
- **Win2000 UI consistency:** Default desktop width `410px`, XDG/crisp pixel icons, regular-weight chrome (`13px` bold titlebar only), and dual desktop + panel support.

## Verification Before Committing

Run the same checks as GitHub Actions. CI installs Qt 6 through
`PySide6-Essentials` and requires `qmllint`. Locally, use the Qt 6 tools
from your distribution or set `QMLLINT` to the path of your Qt 6 executable.

```bash
python3 -m unittest discover -s tests -v
python3 scripts/verify.py
```
