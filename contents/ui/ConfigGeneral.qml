import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kcmutils as KCM

KCM.SimpleKCM {
    id: cfgPage

    property string cfg_themeMode: "plasma2000"
    property string cfg_panelStyle: "bars"
    property alias cfg_pollIntervalSec: pollSpin.value
    property alias cfg_fontScalePct: scaleSpin.value
    property alias cfg_enableAgy: agyCheck.checked
    property alias cfg_enableCodex: codexCheck.checked
    property alias cfg_enableClaude: claudeCheck.checked
    property alias cfg_showAgyThirdParty: agy3pCheck.checked
    property alias cfg_showSparklines: sparkCheck.checked

    onCfg_themeModeChanged: {
        var idx = themeCombo.indexOfValue(cfg_themeMode);
        if (idx >= 0 && themeCombo.currentIndex !== idx) {
            themeCombo.currentIndex = idx;
        }
    }

    onCfg_panelStyleChanged: {
        var idx = panelCombo.indexOfValue(cfg_panelStyle);
        if (idx >= 0 && panelCombo.currentIndex !== idx) {
            panelCombo.currentIndex = idx;
        }
    }

    Kirigami.FormLayout {
        QQC2.ComboBox {
            id: themeCombo
            Kirigami.FormData.label: "Visual theme:"
            textRole: "text"
            valueRole: "value"
            model: [
                { text: "Plasma2000 (Windows 2000 Classic)", value: "plasma2000" },
                { text: "Follow System Plasma Theme", value: "system" }
            ]
            Component.onCompleted: {
                var idx = indexOfValue(cfgPage.cfg_themeMode);
                currentIndex = idx >= 0 ? idx : 0;
            }
            onActivated: cfgPage.cfg_themeMode = currentValue
        }

        QQC2.ComboBox {
            id: panelCombo
            Kirigami.FormData.label: "Panel appearance:"
            textRole: "text"
            valueRole: "value"
            model: [
                { text: "Win2000 provider icons + vertical tray bars", value: "bars" },
                { text: "Provider chips (AGY / CDX / CLD + % + mini bar)", value: "chips" },
                { text: "Single tightest-limit indicator", value: "worst" }
            ]
            Component.onCompleted: {
                var idx = indexOfValue(cfgPage.cfg_panelStyle);
                currentIndex = idx >= 0 ? idx : 0;
            }
            onActivated: cfgPage.cfg_panelStyle = currentValue
        }

        QQC2.SpinBox {
            id: pollSpin
            Kirigami.FormData.label: "Refresh interval (seconds):"
            from: 60
            to: 900
            stepSize: 30
        }

        QQC2.SpinBox {
            id: scaleSpin
            Kirigami.FormData.label: "Text scale (%):"
            from: 85
            to: 150
            stepSize: 5
        }

        QQC2.CheckBox {
            id: sparkCheck
            Kirigami.FormData.label: "Display:"
            text: "Show Task Manager burn-rate sparkline graphs"
        }

        Item { Kirigami.FormData.isSection: true; Kirigami.FormData.label: "Providers" }

        QQC2.CheckBox {
            id: agyCheck
            text: "Antigravity (agy usage --json)"
        }

        QQC2.CheckBox {
            id: agy3pCheck
            enabled: agyCheck.checked
            text: "Include Antigravity Claude & GPT bucket"
        }

        QQC2.CheckBox {
            id: codexCheck
            text: "Codex (codex app-server)"
        }

        QQC2.CheckBox {
            id: claudeCheck
            text: "Claude Code (~/.claude OAuth usage)"
        }
    }
}
