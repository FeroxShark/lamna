import QtQuick
import qs.configuracion
import qs.motion
import qs.theme

// Hora y fecha (día en nombre y número). Dígitos tabulares y crossfade al
// cambiar: el minuto nuevo no mueve nada de lugar.
//
//     Clock { fake: datos }                 en línea: "14:32  martes 6"
//     Clock { fake: datos; stacked: true }  la hora grande y la fecha abajo
//     Clock { fake: datos; compact: true }  chico y con la fecha corta: "14:32  mar 6"
//                                           (la pastilla compacta, ver MaquetaA)
//     Clock { fake: datos; countdown: "14:32" }  la cuenta regresiva del temporizador
//                                           (services/Temporizador), discreta, a la derecha de la fecha
Item {
    id: root

    required property FakeData fake
    property bool stacked: false
    property bool compact: false
    property color timeColor: Theme.text
    property color dateColor: Theme.textMuted
    // Con más peso (el modo gamer, sobre el sólido de la pastilla).
    property bool strong: false
    // Lo que falta del temporizador ("" = no hay): aparece junto a la fecha,
    // chico y en el gris de la fecha; el ancho que suma entra por resorte.
    property string countdown: ""
    readonly property bool counting: countdown !== "" && !stacked
    // Al vaciarse conserva lo último, para que el fade de salida no quede en blanco.
    property string _lastCount: ""
    onCountdownChanged: {
        if (countdown !== "")
            _lastCount = countdown;
    }

    Spring {
        id: countShow
        token: Motion.smooth
        to: root.counting ? 1 : 0
        fade: true
    }
    readonly property real countW: Math.max(0, Math.min(1, countShow.value)) * (Theme.space.sm + count.width)

    implicitWidth: stacked ? Math.max(time.implicitWidth, date.implicitWidth) : time.implicitWidth + Theme.space.sm + date.implicitWidth + countW
    implicitHeight: stacked ? time.implicitHeight + date.implicitHeight : time.implicitHeight

    SwapText {
        id: time

        x: root.stacked ? Math.round((root.width - width) / 2) : 0
        width: implicitWidth
        height: implicitHeight
        text: root.fake.time
        font: root.stacked ? Theme.type.display : root.compact ? (root.strong ? Theme.type.labelStrong : Theme.type.label) : Theme.type.title
        color: root.timeColor
    }
    SwapText {
        id: date

        x: root.stacked ? Math.round((root.width - width) / 2) : time.width + Theme.space.sm
        // En línea, sobre la misma línea de base que la hora.
        y: root.stacked ? time.height : time.baselineOffset - baselineOffset
        width: implicitWidth
        height: implicitHeight
        text: root.compact ? root.fake.dateShort : root.fake.date
        font: root.compact ? (root.strong ? Theme.type.labelStrong : Theme.type.label) : (root.strong ? Theme.type.bodyStrong : Theme.type.body)
        color: root.dateColor
    }

    // El temporizador: un cronómetro y lo que falta, tabulares.
    Row {
        id: count

        x: time.width + Theme.space.sm + date.width + Theme.space.sm
        y: time.baselineOffset - countText.baselineOffset
        spacing: Theme.space.xs
        opacity: Math.max(0, Math.min(1, countShow.value))
        visible: opacity > 0

        Simbolo {
            size: 14
            name: "timer"
            color: root.dateColor
            anchors.verticalCenter: parent.verticalCenter
        }
        Text {
            id: countText

            text: root.countdown !== "" ? root.countdown : root._lastCount
            font: root.compact ? (root.strong ? Theme.type.labelStrong : Theme.type.label) : (root.strong ? Theme.type.bodyStrong : Theme.type.body)
            color: root.dateColor
            renderType: Theme.textRenderType
        }
    }
}
