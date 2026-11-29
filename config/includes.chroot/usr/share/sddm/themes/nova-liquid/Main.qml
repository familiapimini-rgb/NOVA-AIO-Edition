import QtQuick 2.15
import QtQuick.Controls 2.15
import QtQuick.Window 2.15
import SddmComponents 2.0

Rectangle {
    id: root
    width: Screen.width
    height: Screen.height
    property date now: new Date()
    color: "#101b30"
    property int sessionIndex: Math.max(0, sessionModel.lastIndex)
    property string userName: userModel.lastUser !== "" ? userModel.lastUser : "nova"

    function tryLogin() {
        errorText.text = ""
        sddm.login(userEntry.text, passwordEntry.text, sessionIndex)
    }

    Background {
        anchors.fill: parent
        source: Qt.resolvedUrl(config.background)
        fillMode: Image.PreserveAspectCrop
        onStatusChanged: {
            if (status === Image.Error)
                source = Qt.resolvedUrl("wallpaper.svg")
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "#14203a"
        opacity: 0.22
    }

    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: parent.height * 0.105
        spacing: 12

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(root.now, "HH:mm")
            color: "#ffffff"
            font.family: "Inter"
            font.pixelSize: Math.min(root.height * 0.115, 112)
            font.weight: Font.Light
            style: Text.Outline
            styleColor: "#35202d"
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatDate(root.now, "dddd, d 'de' MMMM")
            color: "#f8f6ff"
            font.family: "Inter"
            font.pixelSize: 23
            style: Text.Outline
            styleColor: "#30253a"
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }

    Rectangle {
        id: loginSurface
        width: Math.min(430, root.width * 0.84)
        height: 286
        radius: 30
        color: "#d9e7f5"
        opacity: 0.19
        border.color: "#e8f4ff"
        border.width: 1
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: root.height * 0.19
    }

    Column {
        anchors.centerIn: loginSurface
        width: loginSurface.width - 58
        spacing: 13

        Rectangle {
            width: 82
            height: 82
            radius: 41
            color: "#edf5ff"
            border.color: "#ffffff"
            border.width: 3
            anchors.horizontalCenter: parent.horizontalCenter

            Text {
                anchors.centerIn: parent
                text: "N"
                color: "#3567a0"
                font.family: "Inter"
                font.pixelSize: 43
                font.weight: Font.DemiBold
            }
        }

        Text {
            text: userEntry.text
            anchors.horizontalCenter: parent.horizontalCenter
            color: "#ffffff"
            font.family: "Inter"
            font.pixelSize: 20
            font.weight: Font.Medium
        }

        Rectangle {
            width: parent.width
            height: 48
            radius: 24
            color: "#a8d3e8"
            opacity: 0.42
            border.color: "#edf8ff"
            border.width: 1

            TextInput {
                id: userEntry
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                verticalAlignment: TextInput.AlignVCenter
                color: "#ffffff"
                selectedTextColor: "#173455"
                selectionColor: "#d7ebff"
                font.family: "Inter"
                font.pixelSize: 15
                text: root.userName
                selectByMouse: true
                activeFocusOnTab: true
                KeyNavigation.tab: passwordEntry
            }
        }

        Rectangle {
            width: parent.width
            height: 50
            radius: 25
            color: "#a8d3e8"
            opacity: 0.48
            border.color: "#f5fbff"
            border.width: 1

            Row {
                anchors.fill: parent
                anchors.leftMargin: 17
                anchors.rightMargin: 10
                spacing: 8

                TextInput {
                    id: passwordEntry
                    width: parent.width - 54
                    height: parent.height
                    verticalAlignment: TextInput.AlignVCenter
                    color: "#ffffff"
                    selectedTextColor: "#173455"
                    selectionColor: "#d7ebff"
                    font.family: "Inter"
                    font.pixelSize: 15
                    echoMode: TextInput.Password
                    clip: true
                    activeFocusOnTab: true
                    KeyNavigation.backtab: userEntry
                    Keys.onReturnPressed: root.tryLogin()
                    Keys.onEnterPressed: root.tryLogin()
                }

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: "#f4f8ff"
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        anchors.centerIn: parent
                        text: "→"
                        color: "#315b8c"
                        font.pixelSize: 23
                        font.weight: Font.DemiBold
                    }

                    MouseArea {
                        anchors.fill: parent
                        onClicked: root.tryLogin()
                    }
                }
            }
        }

        Text {
            id: errorText
            anchors.horizontalCenter: parent.horizontalCenter
            color: "#fff0f0"
            font.family: "Inter"
            font.pixelSize: 12
        }
    }

    Row {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 28
        anchors.bottomMargin: 24
        spacing: 16

        Rectangle {
            width: 42
            height: 42
            radius: 21
            color: "#c7d9ec"
            opacity: 0.4
            Text { anchors.centerIn: parent; text: "⏻"; color: "white"; font.pixelSize: 22 }
            MouseArea { anchors.fill: parent; onClicked: sddm.powerOff() }
        }

        Rectangle {
            width: 42
            height: 42
            radius: 21
            color: "#c7d9ec"
            opacity: 0.4
            Text { anchors.centerIn: parent; text: "↻"; color: "white"; font.pixelSize: 22 }
            MouseArea { anchors.fill: parent; onClicked: sddm.reboot() }
        }
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            passwordEntry.text = ""
            errorText.text = "No se pudo iniciar sesión. Comprueba la contraseña."
            passwordEntry.forceActiveFocus()
        }
        function onInformationMessage(message) {
            errorText.text = message
        }
    }

    Component.onCompleted: {
        if (userEntry.text.length === 0)
            userEntry.forceActiveFocus()
        else
            passwordEntry.forceActiveFocus()
    }
}
