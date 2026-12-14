import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid

Item {
    id: full

    required property var rootItem
    required property var theme

    readonly property bool showSparklines: Plasmoid.configuration.showSparklines !== false

    // Standard Plasma2000 stackable desktop column width (410px)
    implicitWidth: 410
    implicitHeight: Math.min(760, Math.max(240, mainCol.implicitHeight + 14))
    Layout.minimumWidth: 340
    Layout.preferredWidth: 410
    Layout.minimumHeight: 200
    Layout.preferredHeight: implicitHeight

    // Outer Win2000 dialog / System Monitor frame
    BevelBox {
        anchors.fill: parent
        theme: full.theme
        style: "raised2"
        fillColor: theme.face
    }

    ColumnLayout {
        id: mainCol
        anchors.fill: parent
        anchors.margins: 5
        spacing: 7

        // Classic Win2000 active titlebar gradient (#0A246A -> #A6CAF0)
        Rectangle {
            id: titleBar
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.minimumHeight: Math.round(26 * theme.scale)
            Layout.preferredHeight: Math.round(26 * theme.scale)
            Layout.maximumHeight: Math.round(26 * theme.scale)
            radius: theme.isClassic ? 0 : 3
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: theme.titleStart }
                GradientStop { position: 1.0; color: theme.titleEnd }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 7
                anchors.rightMargin: 4
                spacing: 7

                // Classic 14x14 oscilloscope icon
                Rectangle {
                    width: 14
                    height: 14
                    color: "#000000"
                    border.width: 1
                    border.color: "#FFFFFF"
                    Rectangle { x: 2; y: 8; width: 2; height: 4; color: "#00E600" }
                    Rectangle { x: 6; y: 5; width: 2; height: 7; color: "#00E600" }
                    Rectangle { x: 10; y: 2; width: 2; height: 10; color: "#FFAA00" }
                }

                Text {
                    text: "AI Quota Monitor"
                    font.family: theme.uiFont
                    font.pixelSize: theme.fs(13)
                    font.bold: true
                    color: theme.titleText
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                }

                // Classic Win2000 raised caption refresh button
                Item {
                    id: refreshBtn
                    Layout.preferredWidth: Math.max(62, refreshLbl.implicitWidth + 14)
                    Layout.preferredHeight: Math.round(19 * theme.scale)

                    BevelBox {
                        anchors.fill: parent
                        theme: full.theme
                        style: refreshMouse.pressed ? "sunken1" : "raised1"
                        fillColor: refreshMouse.pressed ? theme.facePressed : theme.face
                    }

                    Text {
                        id: refreshLbl
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: refreshMouse.pressed ? 1 : 0
                        anchors.verticalCenterOffset: refreshMouse.pressed ? 1 : 0
                        text: rootItem.isLoading ? "..." : "Refresh"
                        font.family: theme.uiFont
                        font.pixelSize: theme.fs(11)
                        font.bold: false
                        color: theme.text
                    }

                    MouseArea {
                        id: refreshMouse
                        anchors.fill: parent
                        enabled: !rootItem.isLoading
                        onClicked: rootItem.refresh(true)
                    }
                }
            }
        }

        // Scrollable provider cards list
        QQC2.ScrollView {
            id: cardScroll
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Math.max(60, providersCol.implicitHeight)
            contentWidth: availableWidth
            clip: true
            QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

            ColumnLayout {
                id: providersCol
                width: cardScroll.availableWidth
                spacing: 7

                // Empty / error banner if nothing loaded yet
                BevelBox {
                    visible: (rootItem.providers || []).length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 54
                    theme: full.theme
                    style: "sunken1"
                    fillColor: theme.viewBg

                    Text {
                        anchors.centerIn: parent
                        text: rootItem.isLoading
                            ? "Querying AI providers..."
                            : (rootItem.lastError || "No providers enabled. Configure widget to enable providers.")
                        font.family: theme.uiFont
                        font.pixelSize: theme.fs(12)
                        color: theme.textMuted
                    }
                }

                Repeater {
                    model: rootItem.providers || []
                    delegate: Item {
                        id: provCard
                        required property var modelData
                        readonly property var buckets: modelData.buckets || []
                        readonly property string st: modelData.status || "error"
                        readonly property string sev: modelData.severity || "ok"
                        readonly property var primarySpark: (buckets.length > 0 && buckets[0].sparkline) ? buckets[0].sparkline : []

                        Layout.fillWidth: true
                        implicitHeight: cardInner.implicitHeight + 16

                        BevelBox {
                            anchors.fill: parent
                            theme: full.theme
                            style: "etched"
                            fillColor: theme.face
                        }

                        ColumnLayout {
                            id: cardInner
                            anchors.fill: parent
                            anchors.margins: 8
                            spacing: 6

                            // Provider header row
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: modelData.name || modelData.id
                                    font.family: theme.uiFont
                                    font.pixelSize: theme.fs(13)
                                    font.bold: true
                                    color: theme.text
                                }

                                // Plan badge (Plus / CLI / Pro)
                                BevelBox {
                                    visible: (modelData.plan || "").length > 0
                                    theme: full.theme
                                    style: "sunken1"
                                    fillColor: theme.faceAlt
                                    Layout.preferredWidth: planTxt.implicitWidth + 10
                                    Layout.preferredHeight: Math.round(18 * theme.scale)

                                    Text {
                                        id: planTxt
                                        anchors.centerIn: parent
                                        text: modelData.plan || ""
                                        font.family: theme.uiFont
                                        font.pixelSize: theme.fs(10)
                                        color: theme.textMuted
                                    }
                                }

                                Item { Layout.fillWidth: true }

                                // Status / severity pill
                                Rectangle {
                                    Layout.preferredWidth: pillTxt.implicitWidth + 12
                                    Layout.preferredHeight: Math.round(18 * theme.scale)
                                    radius: theme.isClassic ? 0 : 3
                                    color: {
                                        if (st === "unauthenticated") return theme.faceAlt;
                                        if (st !== "ok") return theme.critColor;
                                        if (sev === "crit") return theme.critColor;
                                        if (sev === "warn") return theme.warnColor;
                                        return theme.okColor;
                                    }
                                    border.width: st === "unauthenticated" ? 1 : 0
                                    border.color: theme.bevelShadow

                                    Text {
                                        id: pillTxt
                                        anchors.centerIn: parent
                                        text: {
                                            if (st === "unauthenticated") return "SIGN IN";
                                            if (st === "not_installed") return "MISSING";
                                            if (st !== "ok") return "ERROR";
                                            if (sev === "crit") return "HIGH";
                                            if (sev === "warn") return "FAST";
                                            return "OK";
                                        }
                                        font.family: theme.uiFont
                                        font.pixelSize: theme.fs(10)
                                        font.bold: true
                                        color: st === "unauthenticated" ? theme.textMuted : "#FFFFFF"
                                    }
                                }
                            }

                            // Non-OK message or cached note
                            Text {
                                visible: (modelData.message || "").length > 0
                                Layout.fillWidth: true
                                text: modelData.message || ""
                                font.family: theme.uiFont
                                font.pixelSize: theme.fs(11)
                                color: st === "ok" ? theme.warnColor : theme.textMuted
                                wrapMode: Text.WordWrap
                            }

                            // Usage buckets (5h, 7d, etc.)
                            Repeater {
                                model: provCard.buckets
                                delegate: ColumnLayout {
                                    required property var modelData
                                    readonly property var b: modelData
                                    Layout.fillWidth: true
                                    spacing: 3

                                    // Bucket title + used% + reset countdown
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Text {
                                            text: b.label || ""
                                            font.family: theme.uiFont
                                            font.pixelSize: theme.fs(12)
                                            font.bold: true
                                            color: theme.text
                                        }

                                        Item { Layout.fillWidth: true }

                                        Text {
                                            text: Math.round(b.usedPct || 0) + "% used"
                                            font.family: theme.monoFont
                                            font.pixelSize: theme.fs(12)
                                            font.bold: true
                                            color: b.severity === "ok" ? theme.text : theme.severityColor(b.severity)
                                        }

                                        Text {
                                            visible: (b.resetsInText || "—") !== "—"
                                            text: "• rst " + b.resetsInText
                                            font.family: theme.uiFont
                                            font.pixelSize: theme.fs(11)
                                            color: theme.textMuted
                                        }
                                    }

                                    // Win2000 segmented progress meter + window-time pace tick
                                    SegmentedMeter {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: Math.round(15 * theme.scale)
                                        theme: full.theme
                                        usedPct: b.usedPct || 0
                                        elapsedPct: b.elapsedPct || 0
                                        severity: b.severity || "ok"
                                    }

                                    // Burn-rate / pace & ETA-to-limit line
                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 5

                                        Text {
                                            text: {
                                                var parts = [];
                                                if (b.paceText) parts.push(b.paceText);
                                                if (b.burnPctPerHour !== null && b.burnPctPerHour !== undefined && b.burnPctPerHour >= 0.1 && b.paceText.indexOf("%/hr") === -1) {
                                                    parts.push(b.burnPctPerHour.toFixed(1) + "%/hr");
                                                }
                                                return parts.join(" · ");
                                            }
                                            font.family: theme.monoFont
                                            font.pixelSize: theme.fs(11)
                                            color: theme.textMuted
                                        }

                                        Item { Layout.fillWidth: true }

                                        Text {
                                            text: b.etaText || ""
                                            font.family: theme.uiFont
                                            font.pixelSize: theme.fs(11)
                                            font.bold: b.willHitLimit === true
                                            color: b.willHitLimit
                                                ? theme.severityColor(b.severity === "ok" ? "warn" : b.severity)
                                                : theme.okColor
                                        }
                                    }
                                }
                            }

                            // Optional classic Win2000 Task Manager sparkline for primary window
                            SparklineGraph {
                                visible: full.showSparklines && st === "ok" && provCard.primarySpark.length > 0
                                Layout.fillWidth: true
                                Layout.preferredHeight: Math.round(28 * theme.scale)
                                theme: full.theme
                                points: provCard.primarySpark
                                severity: provCard.buckets.length > 0 ? (provCard.buckets[0].severity || "ok") : "ok"
                            }
                        }
                    }
                }
            }
        }

        // Classic Win2000 sunken status bar
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: false
            Layout.minimumHeight: Math.round(22 * theme.scale)
            Layout.preferredHeight: Math.round(22 * theme.scale)
            Layout.maximumHeight: Math.round(22 * theme.scale)
            spacing: 3

            BevelBox {
                Layout.fillWidth: true
                Layout.fillHeight: true
                theme: full.theme
                style: "sunken1"
                fillColor: theme.face

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 6
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    elide: Text.ElideRight
                    text: rootItem.isLoading
                        ? "Polling providers..."
                        : (rootItem.updatedLocal ? ("Updated " + rootItem.updatedLocal) : "Ready")
                    font.family: theme.uiFont
                    font.pixelSize: theme.fs(11)
                    color: theme.textMuted
                }
            }

            BevelBox {
                Layout.preferredWidth: legendTxt.implicitWidth + 12
                Layout.fillHeight: true
                theme: full.theme
                style: "sunken1"
                fillColor: theme.face

                Text {
                    id: legendTxt
                    anchors.centerIn: parent
                    text: "| tick = window pace"
                    font.family: theme.uiFont
                    font.pixelSize: theme.fs(11)
                    color: theme.textMuted
                }
            }
        }
    }
}
