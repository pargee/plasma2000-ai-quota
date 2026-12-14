#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ID="org.plasma2000.aiquota"
DEST_DIR="${HOME}/.local/share/plasma/plasmoids/${PLUGIN_ID}"

usage() {
    cat <<EOF
Usage: ./install.sh [OPTIONS]

Options:
  --preview         Launch standalone preview window via plasmawindowed after install
  --restart-shell   Restart plasma-plasmashell.service after install
  --uninstall       Remove installed plasmoid
  -h, --help        Show this help
EOF
}

PREVIEW=0
RESTART=0
UNINSTALL=0

for arg in "$@"; do
    case "$arg" in
        --preview) PREVIEW=1 ;;
        --restart-shell) RESTART=1 ;;
        --uninstall) UNINSTALL=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $arg" >&2; usage; exit 1 ;;
    esac
done

if [[ "$UNINSTALL" -eq 1 ]]; then
    if kpackagetool6 --type Plasma/Applet --show "$PLUGIN_ID" >/dev/null 2>&1; then
        kpackagetool6 --type Plasma/Applet --remove "$PLUGIN_ID"
    else
        rm -rf "$DEST_DIR"
    fi
    echo "Removed ${PLUGIN_ID}."
    exit 0
fi

chmod +x "${SCRIPT_DIR}/contents/scripts/fetch_usage.py"

if kpackagetool6 --type Plasma/Applet --show "$PLUGIN_ID" >/dev/null 2>&1; then
    echo "Upgrading ${PLUGIN_ID}..."
    kpackagetool6 --type Plasma/Applet --upgrade "$SCRIPT_DIR"
else
    echo "Installing ${PLUGIN_ID}..."
    kpackagetool6 --type Plasma/Applet --install "$SCRIPT_DIR"
fi

echo "Installed to ${DEST_DIR}"

if [[ "$RESTART" -eq 1 ]]; then
    echo "Restarting plasmashell..."
    systemctl --user restart plasma-plasmashell.service
fi

if [[ "$PREVIEW" -eq 1 ]]; then
    echo "Launching preview window..."
    exec plasmawindowed "$PLUGIN_ID"
fi
