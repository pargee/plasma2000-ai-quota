import QtQuick

Item {
    id: box

    required property var theme
    // "raised2" | "sunken2" | "raised1" | "sunken1" | "etched"
    property string style: "raised2"
    property color fillColor: theme.face

    Rectangle {
        anchors.fill: parent
        color: box.fillColor
        radius: box.theme.isClassic ? 0 : box.theme.radius
        border.width: box.theme.isClassic ? 0 : 1
        border.color: box.theme.isClassic ? "transparent" : Qt.rgba(box.theme.bevelShadow.r, box.theme.bevelShadow.g, box.theme.bevelShadow.b, 0.35)
    }

    // Classic Win2000 1px or 2px crisp 3D bevels
    readonly property bool isSunken: style === "sunken2" || style === "sunken1"
    readonly property bool isDouble: style === "raised2" || style === "sunken2"
    readonly property bool isEtched: style === "etched"

    // Outer top/left
    Rectangle {
        visible: box.theme.isClassic
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        height: 1
        color: box.isEtched ? box.theme.bevelShadow : (box.isSunken ? box.theme.bevelShadow : (box.isDouble ? box.theme.bevelLight : box.theme.bevelHighlight))
    }
    Rectangle {
        visible: box.theme.isClassic
        anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom
        width: 1
        color: box.isEtched ? box.theme.bevelShadow : (box.isSunken ? box.theme.bevelShadow : (box.isDouble ? box.theme.bevelLight : box.theme.bevelHighlight))
    }

    // Outer bottom/right
    Rectangle {
        visible: box.theme.isClassic
        anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
        height: 1
        color: box.isEtched ? box.theme.bevelHighlight : (box.isSunken ? box.theme.bevelHighlight : (box.isDouble ? box.theme.bevelDark : box.theme.bevelShadow))
    }
    Rectangle {
        visible: box.theme.isClassic
        anchors.top: parent.top; anchors.right: parent.right; anchors.bottom: parent.bottom
        width: 1
        color: box.isEtched ? box.theme.bevelHighlight : (box.isSunken ? box.theme.bevelHighlight : (box.isDouble ? box.theme.bevelDark : box.theme.bevelShadow))
    }

    // Inner bevel (for 2px Win2000 raised2 / sunken2 / etched)
    Rectangle {
        visible: box.theme.isClassic && (box.isDouble || box.isEtched)
        anchors.top: parent.top; anchors.left: parent.left; anchors.right: parent.right
        anchors.margins: 1
        height: 1
        color: box.isEtched ? box.theme.bevelHighlight : (box.isSunken ? box.theme.bevelDark : box.theme.bevelHighlight)
    }
    Rectangle {
        visible: box.theme.isClassic && (box.isDouble || box.isEtched)
        anchors.top: parent.top; anchors.left: parent.left; anchors.bottom: parent.bottom
        anchors.margins: 1
        width: 1
        color: box.isEtched ? box.theme.bevelHighlight : (box.isSunken ? box.theme.bevelDark : box.theme.bevelHighlight)
    }
    Rectangle {
        visible: box.theme.isClassic && (box.isDouble || box.isEtched)
        anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right
        anchors.margins: 1
        height: 1
        color: box.isEtched ? box.theme.bevelShadow : (box.isSunken ? box.theme.bevelLight : box.theme.bevelShadow)
    }
    Rectangle {
        visible: box.theme.isClassic && (box.isDouble || box.isEtched)
        anchors.top: parent.top; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.margins: 1
        width: 1
        color: box.isEtched ? box.theme.bevelShadow : (box.isSunken ? box.theme.bevelLight : box.theme.bevelShadow)
    }
}
