import QtQuick

// Authentic Windows 2000 segmented progress bar with a window-elapsed pace marker tick.
// When the filled blocks extend past the pace tick, you are burning faster than the window budget.
Item {
    id: meter

    required property var theme
    property real usedPct: 0
    property real elapsedPct: 0
    property string severity: "ok"
    property bool showPaceTick: true

    implicitHeight: 15
    implicitWidth: 180

    BevelBox {
        anchors.fill: parent
        theme: meter.theme
        style: "sunken1"
        fillColor: meter.theme.isClassic ? meter.theme.face : meter.theme.viewBg
    }

    Item {
        id: track
        anchors.fill: parent
        anchors.margins: 2
        clip: true

        readonly property int segW: 7
        readonly property int segGap: 2
        readonly property int segStep: segW + segGap
        readonly property int totalSegments: Math.max(1, Math.floor((width + segGap) / segStep))
        readonly property real clampedUsed: Math.max(0, Math.min(100, meter.usedPct))
        readonly property int filledSegments: clampedUsed <= 0.1
            ? 0
            : Math.max(1, Math.min(totalSegments, Math.round((clampedUsed / 100.0) * totalSegments)))

        // Classic Win2000 segmented blocks
        Row {
            visible: meter.theme.isClassic
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            spacing: track.segGap

            Repeater {
                model: track.filledSegments
                delegate: Rectangle {
                    width: track.segW
                    height: track.height
                    color: meter.theme.meterFillColor(meter.severity)
                }
            }
        }

        // Smooth bar in "Follow System Plasma Theme" mode
        Rectangle {
            visible: !meter.theme.isClassic
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            width: Math.round(track.width * (track.clampedUsed / 100.0))
            radius: 2
            color: meter.theme.meterFillColor(meter.severity)
        }

        // Vertical pace marker tick showing how much of the reset window has elapsed
        Item {
            visible: meter.showPaceTick && meter.elapsedPct > 1.0 && meter.elapsedPct < 99.0
            x: Math.max(0, Math.min(track.width - 2, Math.round(track.width * (meter.elapsedPct / 100.0)) - 1))
            y: 0
            width: 2
            height: track.height
            z: 5

            Rectangle {
                x: 0; y: 0; width: 1; height: parent.height
                color: meter.theme.isClassic ? "#000000" : meter.theme.text
                opacity: 0.85
            }
            Rectangle {
                x: 1; y: 0; width: 1; height: parent.height
                color: "#FFFFFF"
                opacity: 0.85
            }
        }
    }
}
