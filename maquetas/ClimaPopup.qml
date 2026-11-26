pragma ComponentBehavior: Bound

import QtQuick
import qs.configuracion
import qs.i18n
import qs.theme
import qs.ui

// El pronóstico por horas, movido del popup del calendario a su propio popup
// (Ferox 2026-11-19): nace del clima de la pastilla y cuelga debajo. Arriba,
// lo de ahora en grande (ícono, grados y cómo está); abajo, las próximas
// horas con su ícono, los grados y, si va a llover, la probabilidad.
//
//     ClimaPopup { origin: clima; datos: datos }
Popup {
    id: root

    required property PropuestaDatos datos

    objectName: "clima"
    edge: Qt.BottomEdge
    material: Theme.material.regular
    radius: Theme.radius.lg
    padding: Theme.space.md

    readonly property int hourW: Theme.space.xxl + Theme.space.md
    readonly property int contentW: hourW * 6
    readonly property int nowH: Theme.space.xxl + Theme.space.sm
    readonly property int hourH: Theme.space.xl * 3 + Theme.space.xs
    readonly property int gapY: Theme.space.md

    Item {
        width: root.contentW
        height: root.nowH + root.gapY + root.hourH

        // Ahora.
        Row {
            height: root.nowH
            spacing: Theme.space.md

            Simbolo {
                anchors.verticalCenter: parent.verticalCenter
                size: Theme.space.xxl
                name: root.datos.simbolo
                color: root.datos.tinte(root.datos.simbolo)
                filled: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.datos.climaListo ? `${root.datos.grados}°` : "–"
                font: Theme.type.display
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.datos.climaListo ? root.datos.climaTexto : I18n.tr("No weather data")
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }

        // Las horas que vienen.
        Rectangle {
            y: root.nowH + root.gapY / 2
            width: parent.width
            height: 1
            color: Theme.divider
        }
        Row {
            y: root.nowH + root.gapY

            Repeater {
                model: root.datos.horas

                Column {
                    id: hour

                    required property var modelData

                    width: root.hourW
                    height: root.hourH
                    spacing: Theme.space.xs

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: `${parseInt(hour.modelData.hora)} h`
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                    Simbolo {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: hour.modelData.simbolo
                        size: Theme.space.lg + Theme.space.xs
                        color: root.datos.tinte(hour.modelData.simbolo)
                        filled: true
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: `${hour.modelData.grados}°`
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: hour.modelData.lluvia >= 20 ? `${hour.modelData.lluvia}%` : " "
                        font: Theme.type.caption
                        color: Theme.levelLow
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }
}
