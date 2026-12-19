import QtQuick
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support

PlasmoidItem {
    id: root

    // In Plasma2000 mode, draw our own crisp Win2000 chrome without Plasma's soft shadow frame;
    // in system theme mode, let Plasma draw its standard desktop/popup background.
    Plasmoid.backgroundHints: themeTokens.isClassic
        ? PlasmaCore.Types.NoBackground
        : PlasmaCore.Types.DefaultBackground

    // Always use CompactRepresentation on a panel, and FullRepresentation directly on the desktop / standalone window
    preferredRepresentation: (Plasmoid.formFactor === PlasmaCore.Types.Horizontal
                              || Plasmoid.formFactor === PlasmaCore.Types.Vertical)
        ? compactRepresentation
        : fullRepresentation

    property var providers: []
    property var worstBucket: null
    property string overallSeverity: "ok"
    property string updatedLocal: ""
    property string lastError: ""
    property bool isLoading: false

    ThemeTokens {
        id: themeTokens
        mode: Plasmoid.configuration.themeMode || "plasma2000"
        fontScalePct: Plasmoid.configuration.fontScalePct || 100
    }

    readonly property string scriptPath: {
        var u = Qt.resolvedUrl("../scripts/fetch_usage.py").toString();
        if (u.indexOf("file://") === 0) return u.slice(7);
        return u;
    }

    function enabledProvidersCsv() {
        var list = [];
        if (Plasmoid.configuration.enableAgy !== false) list.push("agy");
        if (Plasmoid.configuration.enableCodex !== false) list.push("codex");
        if (Plasmoid.configuration.enableClaude !== false) list.push("claude");
        return list.join(",");
    }

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'";
    }

    function refresh(force) {
        var csv = enabledProvidersCsv();
        if (!csv) {
            providers = [];
            worstBucket = null;
            overallSeverity = "ok";
            lastError = "No providers enabled";
            updateTooltip();
            return;
        }
        isLoading = true;
        var flags = " --providers " + shellQuote(csv);
        if (!Plasmoid.configuration.showAgyThirdParty) {
            flags += " --no-agy-3p";
        }
        if (force) {
            flags += " --force";
        }
        // Reconnecting runs the command again. Unique names permanently grow Plasma's QML property map.
        var cmd = "timeout -k 2 30 python3 " + shellQuote(scriptPath) + flags;
        if (execSource.connectedSources.indexOf(cmd) === -1) execSource.connectSource(cmd);
    }

    function launchProviderCli(providerId, status) {
        var cliCmd = "";
        if (providerId === "claude") {
            cliCmd = (status === "needs_launch") ? "claude" : "claude auth login";
        } else if (providerId === "codex") {
            cliCmd = "codex login";
        } else if (providerId === "agy") {
            cliCmd = "agy login";
        } else {
            return;
        }
        var launchScript =
            "if command -v ghostty >/dev/null 2>&1; then nohup ghostty -e " + cliCmd + " >/dev/null 2>&1 & " +
            "elif command -v konsole >/dev/null 2>&1; then nohup konsole -e " + cliCmd + " >/dev/null 2>&1 & " +
            "elif command -v alacritty >/dev/null 2>&1; then nohup alacritty -e " + cliCmd + " >/dev/null 2>&1 & " +
            "elif command -v xterm >/dev/null 2>&1; then nohup xterm -e " + cliCmd + " >/dev/null 2>&1 & fi";
        var cmd = "sh -c " + shellQuote(launchScript);
        if (actionSource.connectedSources.indexOf(cmd) === -1) actionSource.connectSource(cmd);
        postLaunchRefresh.restart();
    }

    function updateTooltip() {
        var lines = [];
        for (var i = 0; i < providers.length; i++) {
            var p = providers[i];
            if (p.status !== "ok") {
                lines.push(p.name + ": " + (p.message || p.status));
                continue;
            }
            var parts = [];
            var bs = p.buckets || [];
            for (var j = 0; j < Math.min(2, bs.length); j++) {
                var b = bs[j];
                parts.push(b.windowLabel + " " + Math.round(b.usedPct) + "% (" + b.etaText + ")");
            }
            lines.push(p.name + ": " + parts.join(" | "));
        }
        toolTipMainText = updatedLocal
            ? ("AI Quota Monitor (" + updatedLocal + ")")
            : "AI Quota Monitor";
        toolTipSubText = lines.length > 0 ? lines.join("\n") : (lastError || "Click to inspect AI quotas");
    }

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []

        onNewData: function(sourceName, data) {
            disconnectSource(sourceName);
            root.isLoading = false;

            var stdout = (data["stdout"] || "").trim();
            var stderr = (data["stderr"] || "").trim();

            if (!stdout) {
                root.lastError = stderr || "Collector returned no output";
                root.updateTooltip();
                return;
            }

            try {
                var parsed = JSON.parse(stdout);
                root.providers = parsed.providers || [];
                root.worstBucket = parsed.worstBucket || null;
                root.overallSeverity = parsed.severity || "ok";
                root.updatedLocal = parsed.updatedLocal || "";
                root.lastError = "";
            } catch (e) {
                root.lastError = "Failed to parse collector JSON: " + e;
            }
            root.updateTooltip();
        }
    }

    Plasma5Support.DataSource {
        id: actionSource
        engine: "executable"
        connectedSources: []
        onNewData: function(sourceName, data) {
            disconnectSource(sourceName);
        }
    }

    Timer {
        id: postLaunchRefresh
        interval: 8000
        repeat: false
        onTriggered: root.refresh(true)
    }

    Timer {
        id: pollTimer
        interval: Math.max(60, Plasmoid.configuration.pollIntervalSec || 180) * 1000
        running: true
        repeat: true
        onTriggered: root.refresh(false)
    }

    // Re-poll cleanly when user changes provider settings
    Connections {
        target: Plasmoid.configuration
        function onEnableAgyChanged() { root.refresh(false); }
        function onEnableCodexChanged() { root.refresh(false); }
        function onEnableClaudeChanged() { root.refresh(false); }
        function onShowAgyThirdPartyChanged() { root.refresh(false); }
    }

    Component.onCompleted: root.refresh(false)

    compactRepresentation: CompactRepresentation {
        rootItem: root
        theme: themeTokens
    }

    fullRepresentation: FullRepresentation {
        rootItem: root
        theme: themeTokens
    }
}
