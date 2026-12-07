import QtQuick 2.0;
import calamares.slideshow 1.0;

Presentation {
    id: presentation

    Timer {
        interval: 8000
        running: true
        repeat: true
        onTriggered: presentation.goToNextSlide()
    }

    Slide {
        Rectangle { anchors.fill: parent; color: "#2b1a0e" }
        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            color: "#d6be50"; font.pixelSize: 26
            text: "Welcome to Aksara OS\n0.98 (beta)"
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            color: "#b05418"; font.pixelSize: 13
            text: "Installer powered by Calamares"
        }
    }
    Slide {
        Rectangle { anchors.fill: parent; color: "#2b1a0e" }
        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            color: "#d6761e"; font.pixelSize: 26
            text: "Niri is the Aksara desktop.\nPlain i3 is the light X11 choice."
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            color: "#b05418"; font.pixelSize: 13
            text: "Installer powered by Calamares"
        }
    }
    Slide {
        Rectangle { anchors.fill: parent; color: "#2b1a0e" }
        Text {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            color: "#d6be50"; font.pixelSize: 26
            text: "Fast, light, and systemd-free.\nThis is a development build."
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom; anchors.bottomMargin: 18
            color: "#b05418"; font.pixelSize: 13
            text: "Installer powered by Calamares"
        }
    }
}
