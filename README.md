# AI Quota Monitor (Plasma 6 Plasmoid)

A KDE Plasma 6 desktop & panel widget (`org.plasma2000.aiquota`) that tracks your ongoing **Antigravity (`agy`)**, **Codex (`codex`)**, and **Claude Code (`claude`)** usage limits and burn rate, styled natively in the **Windows 2000 / [Plasma2000](https://github.com/pargee/plasma2000)** aesthetic (with a toggle to follow your system Plasma theme).

![AI Quota Monitor in Plasma2000 Theme](screenshots/widget.png)

![AI Quota Monitor in Windows 2000 Taskbar Tray](screenshots/tray.png)

## Features

- **All Three Providers in One Place:**
  - **Antigravity (`agy`):** Queries `agy usage --json` for Gemini 5h & 7d limits (with an optional setting to also show AGY's Claude/GPT bucket).
  - **Codex (`codex`):** Queries `codex app-server --stdio` (`account/rateLimits/read`) using Codex's own auth for 5h & 7d windows and plan info.
  - **Claude Code (`claude`):** Reads your local `~/.claude/.credentials.json` OAuth token and queries Anthropic's OAuth usage endpoint (`5h`, `7d`, and model-specific caps) with built-in response caching and HTTP 429 cooldown backoff.
- **Burn-Rate & Pace Telemetry:**
  - **Window Pace Ratio (`1.8x pace`):** Compares `% used` against `% of reset window elapsed` immediately on the first poll.
  - **Pace Tick Marker:** Each segmented progress bar includes a vertical `|` tick marking how far through the reset window you are—if the bar extends past the tick, you're burning faster than sustainable.
  - **Live Burn Rate & ETA to Limit:** Stores lightweight local samples in `~/.cache/org.plasma2000.aiquota/history.json` to compute active `%/hr` consumption, projected time to 100% (`Limit in ~9m` vs `Safe (~57% at reset)`), and a **Win2000 Task Manager oscilloscope sparkline**.
- **Desktop + Panel Form Factors:**
  - **Desktop Widget:** Lives directly on your desktop as an always-visible Windows 2000 System Monitor panel.
  - **Taskbar / Panel:** Automatically collapses into a compact tray indicator with three selectable styles (**Win2000 provider icons + dual 5h/7d vertical tray bars** by default, `Provider chips`, or `Single tightest-limit indicator`), middle-click to force refresh, left-click to open the Win2000 popup.
- **Themeable & Scalable:** Uses exact Plasma2000 tokens (`#D4D0C8` putty face, crisp 2px bevels, `#0A246A → #A6CAF0` titlebar gradient, segmented `#0A246A` progress blocks) by default, or switch to **Follow System Plasma Theme**, plus an `85%`–`150%` **Text scale** setting for HiDPI/4K displays.

## Prerequisites

- KDE Plasma 6 (`kpackagetool6`, `plasma5support`)
- Python 3 (standard library only — zero pip packages required)
- One or more signed-in CLIs:
  - `agy` (signed in via `agy login`)
  - `codex` (signed in via `codex login`)
  - `claude` (signed in via `claude auth login`)

## Install & Usage

```bash
git clone https://github.com/pargee/plasma2000-ai-quota.git
cd plasma2000-ai-quota

# Install or upgrade the plasmoid
./install.sh

# Optional: test immediately in a standalone window
./install.sh --preview

# Optional: restart plasmashell if upgrading an already-loaded widget
./install.sh --restart-shell
```

### Add to Your Desktop or Taskbar (Plasma 6)

1. Right-click an empty spot on your desktop (or taskbar) → **Enter Edit Mode**
2. Click **Add or Manage Widgets…**
3. Search **AI Quota Monitor** and drag it onto your desktop or panel
4. Right-click the widget → **Configure AI Quota Monitor…** to adjust theme, text scale, panel style, refresh interval, and enabled providers

### Uninstall

```bash
./install.sh --uninstall
```

## Architecture

```text
plasma2000-ai-quota/
├── metadata.json                     # Plasma 6 Applet metadata (org.plasma2000.aiquota)
├── install.sh                        # kpackagetool6 installer / upgrader / uninstaller
└── contents/
    ├── config/
    │   ├── main.xml                  # Configuration schema
    │   └── config.qml                # KCM config page manifest
    ├── scripts/
    │   └── fetch_usage.py            # Parallel provider collector + pace/burn-rate engine
    └── ui/
        ├── main.qml                  # DataSource poller + desktop/panel representation switch
        ├── CompactRepresentation.qml # 32px taskbar widget (chips / Win2k tray bars / worst)
        ├── FullRepresentation.qml    # Win2000 desktop System Monitor / panel popup view
        ├── ThemeTokens.qml           # Plasma2000 tokens + Kirigami.Theme fallback + text scale
        ├── BevelBox.qml              # 1px/2px raised, sunken & etched Win2000 bevels
        ├── SegmentedMeter.qml        # Win2000 segmented progress bar + elapsed-window pace tick
        ├── SparklineGraph.qml        # Win2000 Task Manager oscilloscope burn graph
        └── ConfigGeneral.qml         # Settings UI
```

## Support

Like this project? [Toss me a tip over at Ko-fi](https://ko-fi.com/pargee) — any support is appreciated! ☕

## License

Licensed under **GPL-3.0-or-later** — see [LICENSE](LICENSE) for details.
