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

    readonly property string panelStyle: Plasmoid.configuration.panelStyle || "chips"

    Layout.fillHeight: true
    Layout.minimumWidth: contentRow.implicitWidth + 8
    Layout.preferredWidth: contentRow.implicitWidth + 8
    Layout.maximumWidth: contentRow.implicitWidth + 8

    // Classic Win2000 hover / pressed / expanded 1px bevel
    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 2
        anchors.bottomMargin: 2
        color: (mouseArea.pressed || rootItem.expanded)
            ? theme.facePressed
            : (mouseArea.containsMouse ? theme.faceHover : "transparent")
        radius: theme.radius
    }
    Rectangle {
        visible: theme.isClassic && (mouseArea.containsMouse || mouseArea.pressed || rootItem.expanded)
        anchors.top: parent.top; anchors.topMargin: 2
        anchors.left: parent.left; anchors.right: parent.right
        height: 1
        color: (mouseArea.pressed || rootItem.expanded) ? theme.bevelShadow : theme.bevelHighlight
    }
    Rectangle {
        visible: theme.isClassic && (mouseArea.containsMouse || mouseArea.pressed || rootItem.expanded)
        anchors.top: parent.top; anchors.topMargin: 2
        anchors.bottom: parent.bottom; anchors.bottomMargin: 2
        anchors.left: parent.left
        width: 1
        color: (mouseArea.pressed || rootItem.expanded) ? theme.bevelShadow : theme.bevelHighlight
    }
    Rectangle {
        visible: theme.isClassic && (mouseArea.containsMouse || mouseArea.pressed || rootItem.expanded)
        anchors.bottom: parent.bottom; anchors.bottomMargin: 2
        anchors.left: parent.left; anchors.right: parent.right
        height: 1
        color: (mouseArea.pressed || rootItem.expanded) ? theme.bevelHighlight : theme.bevelShadow
    }
    Rectangle {
        visible: theme.isClassic && (mouseArea.containsMouse || mouseArea.pressed || rootItem.expanded)
        anchors.top: parent.top; anchors.topMargin: 2
        anchors.bottom: parent.bottom; anchors.bottomMargin: 2
        anchors.right: parent.right
        width: 1
        color: (mouseArea.pressed || rootItem.expanded) ? theme.bevelHighlight : theme.bevelShadow
    }

    RowLayout {
        id: contentRow
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: (mouseArea.pressed || rootItem.expanded) ? 1 : 0
        anchors.verticalCenterOffset: (mouseArea.pressed || rootItem.expanded) ? 1 : 0
        spacing: 5

        // Loading / empty fallback
        Text {
            visible: compact.visibleProviders.length === 0
            text: rootItem.isLoading ? "AI …" : "AI —"
            font.family: theme.uiFont
            font.pixelSize: theme.fs(12)
            font.bold: true
            color: theme.textMuted
        }

        // Mode 1: "chips" — compact per-provider label + hottest % + mini bar underneath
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
                            font.bold: true
                            color: theme.text
                        }
                        Text {
                            text: pct + "%"
                            font.family: theme.monoFont
                            font.pixelSize: theme.fs(11)
                            font.bold: sev !== "ok"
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

        // Mode 2: "bars" — iconic Win2000 Task Manager vertical tray meters in a sunken black well
        BevelBox {
            visible: compact.panelStyle === "bars" && compact.visibleProviders.length > 0
            theme: compact.theme
            style: "sunken1"
            fillColor: theme.graphBg
            Layout.preferredWidth: barsRow.implicitWidth + 6
            Layout.preferredHeight: 20
            Layout.alignment: Qt.AlignVCenter

            Row {
                id: barsRow
                anchors.centerIn: parent
                spacing: 3

                Repeater {
                    model: compact.visibleProviders
                    delegate: Item {
                        required property var modelData
                        readonly property real pct: Math.max(0, Math.min(100, modelData.maxUsedPct || 0))
                        readonly property string sev: modelData.severity || "ok"
                        width: 6
                        height: 14

                        // Dark green background track
                        Rectangle {
                            anchors.fill: parent
                            color: theme.graphGrid
                        }
                        // Filled height from bottom
                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: pct <= 0 ? 0 : Math.max(2, Math.round(parent.height * pct / 100.0))
                            color: theme.graphLineColor(sev)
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
                font.pixelSize: theme.fs(12)
                font.bold: true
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
