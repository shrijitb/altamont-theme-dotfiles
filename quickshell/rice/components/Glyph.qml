import QtQuick
import qs

Text {
    color: Theme.text
    font.family: Theme.fontIcon
    font.pixelSize: 17
    verticalAlignment: Text.AlignVCenter
    horizontalAlignment: Text.AlignHCenter
    renderType: Text.QtRendering   // greyscale AA, see Label.qml
}
