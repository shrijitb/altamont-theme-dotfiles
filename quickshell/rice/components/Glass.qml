import QtQuick
import QtQuick.Effects
import qs

// Liquid-glass card. Hyprland blurs what is behind it (layer rule on rice-* namespaces);
// this draws the tinted fill, a 1px rim, a soft top highlight and a gentle shadow.
Item {
    id: root
    property real radius: Theme.radius
    property color fill: Theme.glass
    property bool shadow: true
    default property alias content: inner.data

    // Shadow only (RectangularShadow, same radius as the body). MultiEffect used to draw a second
    // copy of the body on top of its shadow, so the glass appeared twice with mismatched corners.
    RectangularShadow {
        anchors.fill: body
        visible: root.shadow
        radius: root.radius
        offset.y: 3
        blur: 18
        spread: 0
        color: Qt.rgba(0, 0, 0, Theme.mode === "day" ? 0.10 : 0.16)
    }

    Rectangle {
        id: body
        anchors.fill: parent
        radius: root.radius
        color: root.fill
        border.width: 1
        border.color: Theme.rim

        // Top-edge highlight: light catching the rim. Same shape as the body (inset by the 1px rim) and
        // faded out by the gradient, so its corners follow the body exactly. A short strip clamped its
        // corner radius to half its own height and poked out past a pill's semicircular ends.
        Rectangle {
            id: highlight
            anchors { fill: parent; margins: 1 }
            radius: Math.max(0, Math.min(root.radius, Math.min(root.width, root.height) / 2) - 1)
            readonly property real fadeAt: Math.min(0.5, 22 / Math.max(1, height))
            gradient: Gradient {
                GradientStop { position: 0.0; color: Theme.rimTop }
                GradientStop { position: highlight.fadeAt; color: "transparent" }
                GradientStop { position: 1.0; color: "transparent" }
            }
            opacity: 0.35
        }
    }

    Item {
        id: inner
        anchors.fill: parent
    }
}
