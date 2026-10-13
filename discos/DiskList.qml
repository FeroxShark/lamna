import QtQuick
import qs.motion
import qs.theme
import qs.ui

// Una columna de discos (DiskCard). Las tarjetas son un espejo de `disks` en
// un ListModel, con un resorte por tarjeta (y, presencia): un pendrive que se
// enchufa entra con un fade arriba y corre a las demás; uno que se saca se
// va con un fade. Nunca un salto.
//
// Con `animated` en false (la ventana cerrada) el espejo se acomoda sin
// animar: al abrir, todo está ya en su lugar. Lo que no entra en el alto se
// recorre con la rueda.
Flickable {
    id: root

    property var disks: []
    property bool animated: false
    property real cardRadius: Theme.radius.sm
    // El alto de todas las tarjetas, entren o no.
    property real fullHeight: 0

    contentWidth: width
    contentHeight: fullHeight
    boundsBehavior: Flickable.StopAtBounds
    interactive: false
    clip: true

    onDisksChanged: sync()
    onAnimatedChanged: {
        if (!animated)
            sync();
    }
    Component.onCompleted: sync()

    WheelScroll {
        flickable: root
    }

    ListModel {
        id: rows
    }

    // El mismo aparato enchufado de nuevo es la misma tarjeta, aunque el
    // kernel le haya cambiado la letra (sdc → sdd).
    function keyOf(disk: var): string {
        return `${disk.nombre}|${disk.tamano}|${disk.conexion}`;
    }
    function rowIndex(key: string): int {
        for (let i = 0; i < rows.count; i++) {
            if (rows.get(i).key === key)
                return i;
        }
        return -1;
    }
    function drop(key: string) {
        const i = rowIndex(key);
        if (i >= 0 && !rows.get(i).alive)
            rows.remove(i);
    }

    function sync() {
        const seen = new Set();
        let y = 0;
        for (const d of disks) {
            // Dos aparatos iguales (mismo modelo y tamaño) no comparten tarjeta.
            let key = keyOf(d);
            while (seen.has(key))
                key += "'";
            seen.add(key);
            const json = JSON.stringify(d);
            const h = Discos.cardHeight(d);
            const i = rowIndex(key);
            if (i >= 0)
                rows.set(i, { key: key, json: json, alive: true, cardH: h, targetY: y });
            else
                rows.append({ key: key, json: json, alive: true, cardH: h, targetY: y });
            y += h + Discos.cardGap;
        }
        for (let i = rows.count - 1; i >= 0; i--) {
            if (seen.has(rows.get(i).key))
                continue;
            if (animated)
                rows.setProperty(i, "alive", false);
            else
                rows.remove(i);
        }
        fullHeight = Math.max(0, y - Discos.cardGap);
    }

    Repeater {
        model: rows

        Item {
            id: row

            required property string key
            required property string json
            required property bool alive
            required property real cardH
            required property real targetY

            width: root.width
            height: cardH
            y: ry.running ? ry.value : Math.round(ry.value)
            opacity: presence.value
            scale: Motion.scaleAt(Math.max(0, Math.min(1, presence.value)))
            visible: opacity > 0

            onTargetYChanged: {
                if (!root.animated)
                    ry.jump(targetY);
            }
            Component.onCompleted: {
                if (root.animated)
                    presence.jump(0);
            }

            Spring {
                id: ry
                token: Motion.smooth
                to: row.targetY
                precision: 0.5
            }
            Spring {
                id: presence
                token: row.alive ? Motion.snappy : Motion.snappyExit
                to: row.alive ? 1 : 0
                fade: true
                onSettled: {
                    if (!row.alive)
                        Qt.callLater(root.drop, row.key);
                }
            }

            DiskCard {
                anchors.fill: parent
                radius: root.cardRadius
                disk: JSON.parse(row.json)
            }
        }
    }
}
