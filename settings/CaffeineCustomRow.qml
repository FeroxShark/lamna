import QtQuick
import qs.i18n
import qs.theme
import qs.services as Services

// I18n.tr("Other duration") of caffeine mode (Services.Caffeine): a free
// number, in minutes or hours (1 min to 24 h), and the button that turns it on.
// Enter in the field does the same as the button.
//
//     CaffeineCustomRow { width: column.width; divider: true }
ListRow {
    id: row

    // The typed number, in minutes according to the chosen unit; null if invalid.
    readonly property var minutos: {
        const n = Services.Caffeine.parse(field.text + (hours ? "h" : "m"));
        return n !== null && n >= 1 && n <= 24 * 60 ? n : null;
    }
    property bool hours: false

    function prender() {
        if (minutos !== null)
            Services.Caffeine.start(minutos);
        SettingsPanel.keysBack();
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
                    SettingsPanel.keysBack();
                }
            }
        }
        Options {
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
        TextButton {
            objectName: "pantalla.cafeinaPrender"
            anchors.verticalCenter: parent.verticalCenter
            label: I18n.tr("Turn on")
            primary: true
            enabled: row.minutos !== null
            onClicked: row.prender()
        }
    }
}
