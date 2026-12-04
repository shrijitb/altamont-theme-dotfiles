import QtQuick
import qs

Text {
    color: Theme.text
    font.family: Theme.fontUi
    font.pixelSize: Theme.fontSize
    verticalAlignment: Text.AlignVCenter
    elide: Text.ElideRight
    // Greyscale antialiasing: the shell is a translucent layer over blur, where subpixel (LCD)
    // smoothing shows colour fringes.
    renderType: Text.QtRendering
}
