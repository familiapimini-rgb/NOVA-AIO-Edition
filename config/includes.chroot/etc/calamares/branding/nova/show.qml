import QtQuick 2.0
import calamares.slideshow 1.0

Presentation {
    id: presentation

    Slide {
        Image {
            source: "nova-mark.png"
            width: 190
            height: 190
            fillMode: Image.PreserveAspectFit
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -65
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 70
            width: parent.width * 0.76
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#f1f7ff"
            font.family: "Inter"
            font.pixelSize: 23
            font.weight: Font.DemiBold
            text: qsTr("NOVA AIO Edition")
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.verticalCenter
            anchors.topMargin: 110
            width: parent.width * 0.76
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            color: "#b9cce6"
            font.family: "Inter"
            font.pixelSize: 13
            text: qsTr("Un sistema preparado para tu equipo.")
        }
    }

    Slide {
        centeredText: qsTr("Preparando tu escritorio, aplicaciones y controladores.")
    }
    Slide {
        centeredText: qsTr("Configurando usuarios, red y almacenamiento.")
    }
    Slide {
        centeredText: qsTr("Casi listo. NOVA está instalándose en tu equipo.")
    }

    function onActivate() {
        presentation.currentSlide = 0;
    }
    function onLeave() {
        presentation.currentSlide = 0;
    }
}
