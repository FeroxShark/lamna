pragma ComponentBehavior: Bound
import QtQuick
import qs.theme
import qs.services as Services

// "Barra": qué piezas de la pastilla se ven (Services.Ajustes, en los tres
// monitores). La hora y la fecha no se sacan.
Column {
    id: root

    Repeater {
        model: Services.Ajustes.pillNames

        Fila {
            id: row

            required property string modelData

            width: root.width
            name: Services.Ajustes.pillLabels[modelData] ?? modelData
            detail: Services.Ajustes.pillDetails[modelData] ?? ""

            Interruptor {
                objectName: `barra.${row.modelData}`
                checked: Services.Ajustes.pill(row.modelData)
                onToggled: on => Services.Ajustes.setPill(row.modelData, on)
            }
        }
    }
}
