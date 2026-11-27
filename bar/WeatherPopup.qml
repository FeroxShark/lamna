pragma ComponentBehavior: Bound

import QtQuick
import qs.settings
import qs.i18n
import qs.theme
import qs.ui

// The hourly forecast, moved from the calendar popup to its own popup (Ferox
// 2026-11-19): it is born from the pill's weather and hangs below it. On
// top, the current conditions in large (icon, degrees and state); below, the
// coming hours with their icon, degrees and, if it will rain, the
// probability.
//
//     WeatherPopup { origin: weatherChip; barData: barData }
Popup {
    id: root

    required property ProposalData barData

    objectName: "weather"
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

        // Now.
        Row {
            height: root.nowH
            spacing: Theme.space.md

            SymbolIcon {
                anchors.verticalCenter: parent.verticalCenter
                size: Theme.space.xxl
                name: root.barData.symbol
                color: root.barData.tintOf(root.barData.symbol)
                filled: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.barData.weatherReady ? `${root.barData.degrees}°` : "–"
                font: Theme.type.display
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.barData.weatherReady ? root.barData.weatherText : I18n.tr("No weather data")
                font: Theme.type.body
                color: Theme.textMuted
                renderType: Theme.textRenderType
            }
        }

        // The coming hours.
        Rectangle {
            y: root.nowH + root.gapY / 2
            width: parent.width
            height: 1
            color: Theme.divider
        }
        Row {
            y: root.nowH + root.gapY

            Repeater {
                model: root.barData.hours

                Column {
                    id: hour

                    required property var modelData

                    width: root.hourW
                    height: root.hourH
                    spacing: Theme.space.xs

                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: `${parseInt(hour.modelData.hour)} h`
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                    SymbolIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        name: hour.modelData.symbol
                        size: Theme.space.lg + Theme.space.xs
                        color: root.barData.tintOf(hour.modelData.symbol)
                        filled: true
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: `${hour.modelData.degrees}°`
                        font: Theme.type.label
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    Text {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        text: hour.modelData.rain >= 20 ? `${hour.modelData.rain}%` : " "
                        font: Theme.type.caption
                        color: Theme.levelLow
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }
}
