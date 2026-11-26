import QtQuick
import qs.i18n
import qs.theme
import qs.services as Services

// I18n.tr("Other duration") del modo cafeína (Services.Cafeina): un número libre, en
// minutos o en horas (de 1 min a 24 h), y el botón que lo prende. Enter en el
// campo hace lo mismo que el botón.
//
//     FilaCafeinaLibre { width: column.width; divider: true }
Fila {
    id: row

    // El número escrito, en minutos según la unidad elegida; null si no sirve.
    readonly property var minutos: {
        const n = Services.Cafeina.parsear(field.text + (hours ? "h" : "m"));
        return n !== null && n >= 1 && n <= 24 * 60 ? n : null;
    }
    property bool hours: false

    function prender() {
        if (minutos !== null)
            Services.Cafeina.activar(minutos);
        Configuracion.keysBack();
    }

    symbol: "hourglass_empty"
    name: I18n.tr("Other duration")
    detail: field.text !== "" && minutos === null ? I18n.tr("From 1 minute to 24 hours") : I18n.tr("A number of minutes or hours, up to 24 h")
    detailColor: field.text !== "" && minutos === null ? Theme.warning : Theme.textMuted

    Row {
        spacing: Theme.space.sm

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.hitTarget * 2
            height: Theme.hitTarget + Theme.space.xs
            radius: height / 2
            color: Theme.tile
            border.width: field.activeFocus ? Theme.focusWidth : 0
            border.color: Theme.accent

            TextInput {
                id: field

                objectName: "pantalla.cafeinaLibre"
                anchors.fill: parent
                anchors.leftMargin: Theme.space.lg
                anchors.rightMargin: Theme.space.lg
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                font: Theme.type.body
                color: Theme.text
                selectionColor: Theme.activeFill
                selectedTextColor: Theme.text
                renderType: Theme.textRenderType
                selectByMouse: true
                maximumLength: 5
                validator: RegularExpressionValidator {
                    regularExpression: /[0-9.,]{0,5}/
                }
                onAccepted: row.prender()
                Keys.onEscapePressed: {
                    text = "";
                    Configuracion.keysBack();
                }
            }
        }
        Opciones {
            objectName: "pantalla.cafeinaUnidad"
            anchors.verticalCenter: parent.verticalCenter
            options: ["m", "h"]
            labels: ({
                    m: "min",
                    h: "h"
                })
            current: row.hours ? "h" : "m"
            onPicked: name => row.hours = name === "h"
        }
        BotonTexto {
            objectName: "pantalla.cafeinaPrender"
            anchors.verticalCenter: parent.verticalCenter
            label: I18n.tr("Turn on")
            primary: true
            enabled: row.minutos !== null
            onClicked: row.prender()
        }
    }
}
