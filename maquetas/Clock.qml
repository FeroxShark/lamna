import QtQuick
import qs.theme

// Hora y fecha (día en nombre y número). Dígitos tabulares y crossfade al
// cambiar: el minuto nuevo no mueve nada de lugar.
//
//     Clock { fake: datos }                 en línea: "14:32  martes 6"
//     Clock { fake: datos; stacked: true }  la hora grande y la fecha abajo
Item {
    id: root

    required property FakeData fake
    property bool stacked: false
    property color dateColor: Theme.textMuted

    implicitWidth: stacked ? Math.max(time.implicitWidth, date.implicitWidth) : time.implicitWidth + Theme.space.sm + date.implicitWidth
    implicitHeight: stacked ? time.implicitHeight + date.implicitHeight : time.implicitHeight

    SwapText {
        id: time

        x: root.stacked ? Math.round((root.width - width) / 2) : 0
        width: implicitWidth
        height: implicitHeight
        text: root.fake.time
        font: root.stacked ? Theme.type.display : Theme.type.title
    }
    SwapText {
        id: date

        x: root.stacked ? Math.round((root.width - width) / 2) : time.width + Theme.space.sm
        // En línea, sobre la misma línea de base que la hora.
        y: root.stacked ? time.height : time.baselineOffset - baselineOffset
        width: implicitWidth
        height: implicitHeight
        text: root.fake.date
        font: Theme.type.body
        color: root.dateColor
    }
}
