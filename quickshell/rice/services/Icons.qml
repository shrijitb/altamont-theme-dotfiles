pragma Singleton
import QtQuick
import Quickshell

// Material Design glyphs from JetBrainsMono Nerd Font (already installed).
Singleton {
    function g(cp) { return String.fromCodePoint(cp); }

    readonly property string wifiOff: g(0xF092D)
    readonly property var wifi: [g(0xF091F), g(0xF0922), g(0xF0925), g(0xF0928)]
    readonly property string ethernet: g(0xF0200)
    readonly property string offline: g(0xF0319)
    readonly property string bluetooth: g(0xF00AF)
    readonly property string bluetoothOn: g(0xF00B1)
    readonly property string bluetoothOff: g(0xF00B2)
    readonly property string volMute: g(0xF075F)
    readonly property string volLow: g(0xF057F)
    readonly property string volMid: g(0xF0580)
    readonly property string volHigh: g(0xF057E)
    readonly property string mic: g(0xF036C)
    readonly property string micOff: g(0xF036D)
    readonly property string bell: g(0xF009A)
    readonly property string bellOff: g(0xF009B)
    readonly property string bellDot: g(0xF117D)
    readonly property string music: g(0xF075A)
    readonly property string play: g(0xF040A)
    readonly property string pause: g(0xF03E4)
    readonly property string next: g(0xF04AD)
    readonly property string prev: g(0xF04AE)
    readonly property string power: g(0xF0425)
    readonly property string lock: g(0xF033E)
    readonly property string logout: g(0xF0343)
    readonly property string sleep: g(0xF04B2)
    readonly property string restart: g(0xF0709)
    readonly property string close: g(0xF0156)
    readonly property string search: g(0xF0349)
    readonly property string sun: g(0xF05A8)
    readonly property string moon: g(0xF0594)
    readonly property string auto: g(0xF0E58)
    readonly property string chevronL: g(0xF0141)
    readonly property string chevronR: g(0xF0142)
    readonly property string record: g(0xF044A)
    readonly property string screenshot: g(0xF0104)
    readonly property string leaf: g(0xF032A)
    readonly property string speedometer: g(0xF04C5)
    readonly property string maximize: g(0xF05AF)
    readonly property string restore: g(0xF05B2)
    readonly property string unanchor: g(0xF0031)
}
