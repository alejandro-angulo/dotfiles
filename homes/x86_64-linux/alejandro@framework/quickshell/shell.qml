import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick

ShellRoot {
    id: root

    FileView {
        id: limitFile
        path: "/var/lib/battery-charge-limit"
        watchChanges: true
        atomicWrites: false
        onFileChanged: reload()
    }

    IpcHandler {
        target: "battery"

        function toggle(): void {
            batteryPopup.visible = !batteryPopup.visible;
        }

        function show(): void {
            batteryPopup.visible = true;
        }

        function hide(): void {
            batteryPopup.visible = false;
        }
    }

    // Close the popup when clicking anywhere outside of it.
    HyprlandFocusGrab {
        id: batteryGrab
        windows: [ batteryPopup ]
        active: batteryPopup.visible
        onCleared: batteryPopup.visible = false
    }

    PanelWindow {
        id: batteryPopup
        visible: false
        anchors {
            top: true
            right: true
        }
        margins {
            top: 12
            right: 12
        }
        implicitWidth: 360
        implicitHeight: 160
        color: "transparent"
        exclusiveZone: 0
        aboveWindows: true
        focusable: true

        onVisibleChanged: {
            if (visible) {
                Qt.callLater(() => popupContent.forceActiveFocus());
            } else {
                // Don't lose the last change when dismissing the popup.
                limitSlider.flush();
            }
        }

        Rectangle {
            id: popupContent
            anchors.fill: parent
            radius: 12
            color: "#1e1e2e"
            border.color: "#313244"
            border.width: 2
            focus: true

            Keys.onPressed: (event) => {
                switch (event.key) {
                case Qt.Key_Up:
                case Qt.Key_Right:
                    limitSlider.adjust(5);
                    event.accepted = true;
                    break;
                case Qt.Key_Down:
                case Qt.Key_Left:
                    limitSlider.adjust(-5);
                    event.accepted = true;
                    break;
                case Qt.Key_Enter:
                case Qt.Key_Return:
                case Qt.Key_Escape:
                    batteryPopup.visible = false;
                    event.accepted = true;
                    break;
                }
            }

            // Close button inside the popup.
            Text {
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: 12
                }
                text: "✕"
                color: closeArea.containsMouse ? "#f38ba8" : "#6c7086"
                font.pixelSize: 18

                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    onClicked: batteryPopup.visible = false
                }
            }

            Column {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 12

                Text {
                    text: "Battery charge limit"
                    color: "#cdd6f4"
                    font.bold: true
                    font.pixelSize: 16
                }

                Text {
                    text: `${Math.round(limitSlider.value)}%`
                    color: "#89b4fa"
                    font.pixelSize: 28
                    font.bold: true
                }

                Item {
                    id: limitSlider
                    width: parent.width
                    height: 28

                    property int minimum: 50
                    property int maximum: 100
                    property int step: 5
                    property int value: 80
                    property bool writePending: false

                    function clamp(value) {
                        return Math.max(minimum, Math.min(maximum, value));
                    }

                    function queueWrite() {
                        writePending = true;
                        writeTimer.restart();
                    }

                    function flush() {
                        if (!writePending) {
                            return;
                        }
                        writeTimer.stop();
                        writePending = false;
                        limitFile.setText(value.toString());
                    }

                    function setValue(newValue) {
                        const next = clamp(Math.round(newValue));
                        if (next === value) {
                            return;
                        }
                        value = next;
                        queueWrite();
                    }

                    function adjust(delta) {
                        setValue(value + delta);
                    }

                    function setFromPosition(x) {
                        const ratio = Math.max(0, Math.min(1, x / width));
                        const raw = minimum + ratio * (maximum - minimum);
                        setValue(Math.round(raw / step) * step);
                    }

                    Timer {
                        id: writeTimer
                        interval: 250
                        repeat: false
                        onTriggered: limitSlider.flush()
                    }

                    Component.onCompleted: value = clamp(parseInt(limitFile.text()) || 80)

                    Connections {
                        target: limitFile
                        function onTextChanged() {
                            limitSlider.value = parseInt(limitFile.text()) || limitSlider.value;
                        }
                    }

                    Rectangle {
                        id: track
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: 8
                        radius: 4
                        color: "#45475a"
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: track.width * ((limitSlider.value - limitSlider.minimum) / (limitSlider.maximum - limitSlider.minimum))
                        height: track.height
                        radius: track.radius
                        color: "#89b4fa"
                    }

                    Rectangle {
                        width: 20
                        height: 20
                        radius: 10
                        color: "#cdd6f4"
                        border.color: "#89b4fa"
                        border.width: 2
                        anchors.verticalCenter: parent.verticalCenter
                        x: track.width * ((limitSlider.value - limitSlider.minimum) / (limitSlider.maximum - limitSlider.minimum)) - width / 2
                    }

                    MouseArea {
                        anchors.fill: parent
                        onPressed: (mouse) => limitSlider.setFromPosition(mouse.x)
                        onPositionChanged: (mouse) => {
                            if (pressed) {
                                limitSlider.setFromPosition(mouse.x);
                            }
                        }
                        onReleased: limitSlider.flush()
                    }
                }
            }

            // Capture wheel events above the popup content. NoButton lets
            // clicks pass through to the slider and close button.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: (wheel) => {
                    const delta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.pixelDelta.y;
                    if (delta > 0) {
                        limitSlider.adjust(5);
                        wheel.accepted = true;
                    } else if (delta < 0) {
                        limitSlider.adjust(-5);
                        wheel.accepted = true;
                    }
                }
            }
        }
    }
}
