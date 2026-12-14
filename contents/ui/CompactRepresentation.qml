import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid

Item {
    id: compact

    required property var rootItem
    required property var theme

    readonly property var visibleProviders: {
        var list = rootItem.providers || [];
        var active = [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].status === "ok" && list[i].buckets && list[i].buckets.length > 0) {
                active.push(list[i]);
            }
        }
        return active;
    }

    // All configured/present providers (keeps needs_launch / unauthenticated visible in tray bars)
    readonly property var trayProviders: {
        var list = rootItem.providers || [];
        var out = [];
        for (var i = 0; i < list.length; i++) {
            if (list[i].status !== "not_installed") {
                out.push(list[i]);
            }
        }
        return out;
    }

    function providerIconUrl(id) {
        if (id === "agy") return Qt.resolvedUrl("../icons/provider-agy.svg");
        if (id === "codex") return Qt.resolvedUrl("../icons/provider-codex.svg");
        if (id === "claude") return Qt.resolvedUrl("../icons/provider-claude.svg");
        return "";
    }

    readonly property string panelStyle: Plasmoid.configuration.panelStyle || "bars"

    Layout.fillHeight: true
    Layout.minimumWidth: contentRow.implicitWidth + 12
    Layout.preferredWidth: contentRow.implicitWidth + 12
    Layout.maximumWidth: contentRow.implicitWidth + 12

    // Classic Win2000 flat-on-bar at rest -> outset on hover -> sunken when pressed/expanded
    BevelBox {
        visible: mouseArea.containsMouse || mouseArea.pressed || rootItem.expanded
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        theme: compact.theme
        style: (mouseArea.pressed || rootItem.expanded) ? "sunken1" : "raised1"
        fillColor: (mouseArea.pressed || rootItem.expanded)
            ? theme.facePressed
            : theme.faceHover
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: (mouseArea.pressed || rootItem.expanded) ? 1 : 0
        anchors.verticalCenterOffset: (mouseArea.pressed || rootItem.expanded) ? 1 : 0
        spacing: 6

        // Loading / empty fallback
        Text {
            visible: (compact.panelStyle === "bars" ? compact.trayProviders.length : compact.visibleProviders.length) === 0
            text: rootItem.isLoading ? "AI …" : "AI —"
            font.family: theme.uiFont
            font.pixelSize: theme.fs(11)
            color: theme.textMuted
        }

        // Mode 1 (default): "bars" — per-provider pixel icon + Win2000 Task Manager vertical bar well (5h + 7d)
        Repeater {
            model: (compact.panelStyle === "bars") ? compact.trayProviders : []
            delegate: RowLayout {
                id: provEntry
                required property var modelData
                readonly property string st: modelData.status || "error"
                readonly property var bs: modelData.buckets || []
                readonly property bool isOk: st === "ok" && bs.length > 0
                readonly property var b0: bs.length > 0 ? bs[0] : null
                readonly property var b1: bs.length > 1 ? bs[1] : null

                spacing: 2
                Layout.alignment: Qt.AlignVCenter

                Image {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    Layout.alignment: Qt.AlignVCenter
                    source: compact.providerIconUrl(provEntry.modelData.id)
                    sourceSize.width: 16
                    sourceSize.height: 16
                    smooth: false
                    opacity: provEntry.isOk ? 1.0 : 0.6
                }

                BevelBox {
                    theme: compact.theme
                    style: "sunken1"
                    fillColor: compact.theme.graphBg
                    Layout.preferredWidth: (provEntry.isOk && provEntry.b1 !== null) ? 14 : 10
                    Layout.preferredHeight: 18
                    Layout.alignment: Qt.AlignVCenter

                    // Live dual vertical bars (left = primary/5h, right = secondary/7d)
                    Row {
                        visible: provEntry.isOk
                        anchors.fill: parent
                        anchors.margins: 2
                        spacing: 2

                        Item {
                            id: bar0
                            readonly property real pct: provEntry.b0 ? Math.max(0, Math.min(100, provEntry.b0.usedPct || 0)) : 0
                            readonly property string sev: provEntry.b0 ? (provEntry.b0.severity || "ok") : "ok"
                            width: provEntry.b1 !== null ? 4 : 6
                            height: parent.height

                            Rectangle {
                                anchors.fill: parent
                                color: compact.theme.graphGrid
                            }
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: bar0.pct <= 0 ? 0 : Math.max(2, Math.round(bar0.height * bar0.pct / 100.0))
                                color: compact.theme.graphLineColor(bar0.sev)
                            }
                        }

                        Item {
                            id: bar1
                            visible: provEntry.b1 !== null
                            readonly property real pct: provEntry.b1 ? Math.max(0, Math.min(100, provEntry.b1.usedPct || 0)) : 0
                            readonly property string sev: provEntry.b1 ? (provEntry.b1.severity || "ok") : "ok"
                            width: 4
                            height: parent.height

                            Rectangle {
                                anchors.fill: parent
                                color: compact.theme.graphGrid
                            }
                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: bar1.pct <= 0 ? 0 : Math.max(2, Math.round(bar1.height * bar1.pct / 100.0))
                                color: compact.theme.graphLineColor(bar1.sev)
                            }
                        }
                    }

                    // Non-OK / needs_launch / sign-in dim bar indicator
                    Item {
                        visible: !provEntry.isOk
                        anchors.fill: parent
                        anchors.margins: 2
                        Rectangle {
                            anchors.fill: parent
                            color: "#1A1A1A"
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: parent.width - 2
                            height: 2
                            color: provEntry.st === "needs_launch" ? compact.theme.graphLineWarn : compact.theme.textDisabled
                        }
                    }
                }
            }
        }

        // Mode 2: "chips" — compact per-provider label + hottest % + mini bar underneath
        Repeater {
            model: (compact.panelStyle === "chips") ? compact.visibleProviders : []
            delegate: Item {
                required property var modelData
                readonly property real pct: Math.round(modelData.maxUsedPct || 0)
                readonly property string sev: modelData.severity || "ok"

                Layout.preferredWidth: chipCol.implicitWidth
                Layout.preferredHeight: 22
                Layout.alignment: Qt.AlignVCenter

                ColumnLayout {
                    id: chipCol
                    anchors.centerIn: parent
                    spacing: 1

                    RowLayout {
                        spacing: 3
                        Text {
                            text: modelData.shortName || ""
                            font.family: theme.uiFont
                            font.pixelSize: theme.fs(11)
                            color: theme.text
                        }
                        Text {
                            text: pct + "%"
                            font.family: theme.monoFont
                            font.pixelSize: theme.fs(11)
                            color: sev === "ok" ? theme.text : theme.severityColor(sev)
                        }
                    }

                    // 4px classic sunken mini bar
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        color: theme.isClassic ? theme.bevelShadow : Qt.rgba(theme.text.r, theme.text.g, theme.text.b, 0.18)

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: theme.isClassic ? 1 : 0
                            color: theme.isClassic ? theme.face : "transparent"

                            Rectangle {
                                anchors.top: parent.top
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                width: Math.max(pct > 0 ? 1 : 0, Math.round(parent.width * Math.min(100, pct) / 100.0))
                                color: theme.meterFillColor(sev)
                            }
                        }
                    }
                }
            }
        }

        // Mode 3: "worst" — single tightest-quota provider readout
        RowLayout {
            visible: compact.panelStyle === "worst" && rootItem.worstBucket !== null
            spacing: 4

            Rectangle {
                width: 7
                height: 7
                radius: theme.isClassic ? 0 : 4
                color: theme.severityColor(rootItem.worstBucket ? rootItem.worstBucket.severity : "ok")
            }
            Text {
                text: rootItem.worstBucket
                    ? (rootItem.worstBucket.provider + " " + Math.round(rootItem.worstBucket.usedPct) + "%")
                    : ""
                font.family: theme.monoFont
                font.pixelSize: theme.fs(11)
                color: rootItem.worstBucket && rootItem.worstBucket.severity !== "ok"
                    ? theme.severityColor(rootItem.worstBucket.severity)
                    : theme.text
            }
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onClicked: function(mouse) {
            if (mouse.button === Qt.MiddleButton) {
                rootItem.refresh(true);
            } else {
                rootItem.expanded = !rootItem.expanded;
            }
        }
    }
}
