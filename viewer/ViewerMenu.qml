pragma ComponentBehavior: Bound

import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// El menú de click derecho del visor (pedido de Ferox 2026-11-07): copiar la
// imagen, el archivo o la ruta, mostrarlo en la carpeta, abrirlo con otra app
// y mandarlo a la papelera. El mismo vidrio y las mismas filas que el menú de
// la bandeja y el de "Finalizar tarea" (maquetas/WindowMenu), en material
// opaco como el resto del visor (una ventana normal no tiene blur).
//
// Nace en el cursor y crece desde ahí; si no entra, se da vuelta hacia el otro
// lado. "Abrir con…" cambia las filas en el lugar por las apps (con "Volver"
// arriba), con un fundido. "Mover a la papelera" pide un segundo click: la
// fila pasa a "Confirmar: a la papelera" en rojo.
//
// No ejecuta nada: pide `triggered(accion, extra)` y se cierra. Siempre está
// en la escena (cerrado es opacidad 0).
Item {
    id: root

    property bool open: false
    // El archivo y si es un video (en un video no hay "Copiar imagen").
    property string path: ""
    property bool video: false
    // "main" o "apps".
    property string page: "main"
    property bool confirmTrash: false
    // La fila iluminada (-1 = ninguna): la del mouse o la del teclado.
    property int current: -1
    // Dónde se hizo el click.
    property point at

    signal triggered(string accion, string extra)

    objectName: "menuVisor"

    readonly property real margin: Theme.space.sm
    readonly property real padding: Theme.space.xs
    readonly property real rowH: Theme.hitTarget - Theme.space.xs
    readonly property real minW: Theme.space.xxl * 5
    readonly property real maxW: Theme.space.xxl * 9

    // [{ id, label, icon (Material Symbols) o appIcon, more, danger }]
    readonly property var entries: page === "apps" ? _appRows() : _mainRows()

    function _mainRows(): var {
        const r = [];
        if (!video)
            r.push({ id: "copiar-imagen", label: I18n.tr("Copy image"), icon: "content_copy" });
        r.push({ id: "copiar-archivo", label: I18n.tr("Copy file"), icon: "file_copy" });
        r.push({ id: "copiar-ruta", label: I18n.tr("Copy path"), icon: "link" });
        r.push({ id: "carpeta", label: I18n.tr("Show in folder"), icon: "folder_open" });
        r.push({ id: "abrir-con", label: I18n.tr("Open with…"), icon: "open_in_new", more: true });
        r.push(confirmTrash ? { id: "papelera", label: I18n.tr("Confirm: move to trash"), icon: "delete", danger: true } : { id: "papelera?", label: I18n.tr("Move to trash"), icon: "delete" });
        return r;
    }
    function _appRows(): var {
        const r = [{ id: "volver", label: I18n.tr("Back"), icon: "arrow_back" }];
        for (const a of Viewer.apps)
            r.push({ id: "abrir", extra: a.id, label: a.name, appIcon: a.icon });
        if (Viewer.apps.length === 0)
            r.push({ id: "none", label: Viewer.appsLoading ? I18n.tr("Looking for apps…") : I18n.tr("No other apps"), icon: "hourglass_empty", inert: true });
        return r;
    }

    property real naturalW: minW
    readonly property real targetW: Math.ceil(Math.max(minW, Math.min(maxW, naturalW, width - margin * 2)))
    readonly property real targetH: Math.round(Math.min(entries.length * rowH + padding * 2, height - margin * 2))
    // Abajo a la derecha del cursor; si no entra, del otro lado.
    readonly property bool flipX: at.x + targetW > width - margin
    readonly property bool flipY: at.y + targetH > height - margin
    readonly property real targetX: Math.round(Math.max(margin, Math.min(flipX ? at.x - targetW : at.x, width - targetW - margin)))
    readonly property real targetY: Math.round(Math.max(margin, Math.min(flipY ? at.y - targetH : at.y, height - targetH - margin)))

    readonly property real progress: reveal.value
    readonly property bool busy: reveal.running || heightSpring.running || widthSpring.running

    function show(x: real, y: real, p: string, isVideo: bool) {
        at = Qt.point(x, y);
        path = p;
        video = isVideo;
        page = "main";
        confirmTrash = false;
        current = -1;
        Viewer.loadApps(p);
        if (reveal.value <= 0) {
            Qt.callLater(measure);
            widthSpring.jump(targetW);
            heightSpring.jump(targetH);
        }
        open = true;
    }
    function close() {
        open = false;
        current = -1;
    }
    function goPage(p: string) {
        page = p;
        current = -1;
        swap.jump(0);
        Qt.callLater(measure);
    }

    function activate(index: int) {
        const e = entries[index];
        if (!open || !e || e.inert)
            return;
        switch (e.id) {
        case "abrir-con":
            goPage("apps");
            return;
        case "volver":
            goPage("main");
            return;
        case "papelera?":
            confirmTrash = true;
            return;
        }
        triggered(e.id, e.extra ?? "");
        close();
    }

    // Una tecla: "arriba", "abajo", "enter", "izquierda", "derecha" o "esc".
    function key(name: string): bool {
        if (!open)
            return false;
        const n = entries.length;
        switch (name) {
        case "arriba":
        case "abajo":
            {
                const step = name === "abajo" ? 1 : -1;
                const from = current >= 0 ? current : (step > 0 ? -1 : 0);
                current = (((from + step) % n) + n) % n;
                return true;
            }
        case "derecha":
            if (current >= 0 && entries[current].more)
                activate(current);
            return true;
        case "izquierda":
            if (page === "apps")
                goPage("main");
            return true;
        case "enter":
            if (current >= 0)
                activate(current);
            return true;
        case "esc":
            if (page === "apps")
                goPage("main");
            else
                close();
            return true;
        }
        return false;
    }

    onPathChanged: confirmTrash = false

    Spring {
        id: reveal
        token: root.open ? Motion.smooth : Motion.smoothExit
        to: root.open ? 1 : 0
        fade: true
    }
    Spring {
        id: widthSpring
        token: Motion.smooth
        to: root.targetW
    }
    Spring {
        id: heightSpring
        token: Motion.smooth
        to: root.targetH
    }
    // Las filas nuevas (otra página) entran con un fundido.
    Spring {
        id: swap
        token: Motion.smooth
        to: 1
        fade: true
    }

    // Click afuera: cierra (y no llega a la foto).
    MouseArea {
        anchors.fill: parent
        enabled: root.open
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: root.close()
        onWheel: wheel => wheel.accepted = true
    }

    Item {
        id: panel

        x: root.targetX
        y: root.targetY
        width: widthSpring.value
        height: heightSpring.value
        opacity: Math.max(0, Math.min(1, root.progress))
        enabled: root.open
        visible: opacity > 0

        // Crece desde el cursor.
        transform: Scale {
            origin.x: root.at.x - panel.x
            origin.y: root.at.y - panel.y
            xScale: Motion.scaleAt(root.progress)
            yScale: xScale
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: wheel => wheel.accepted = true
        }

        Surface {
            anchors.fill: parent
            material: Theme.material.opaque
            radius: Theme.radius.md
            outline: Theme.outline
            sheen: Theme.sheen
        }

        Item {
            x: root.padding
            y: root.padding
            width: panel.width - root.padding * 2
            height: Math.max(0, panel.height - root.padding * 2)
            clip: true
            opacity: swap.value

            Column {
                id: column

                width: parent.width

                Repeater {
                    id: rows

                    model: root.entries
                    onCountChanged: Qt.callLater(root.measure)

                    Item {
                        id: row

                        required property int index
                        required property var modelData
                        readonly property bool lit: root.current === index && !modelData.inert
                        readonly property color ink: modelData.danger ? Theme.critical : modelData.inert ? Theme.textMuted : Theme.text
                        readonly property real naturalW: Theme.space.sm * 3 + iconBox.width + Math.ceil(label.implicitWidth) + (modelData.more ? chevron.width + Theme.space.sm : 0)

                        width: column.width
                        height: root.rowH

                        onNaturalWChanged: Qt.callLater(root.measure)

                        Spring {
                            id: lightSpring
                            token: row.lit ? Motion.snappy : Motion.hoverLeave
                            to: row.lit ? 1 : 0
                            fade: true
                        }
                        Spring {
                            id: pressSpring
                            token: area.pressed ? Motion.snappy : Motion.snappyExit
                            to: area.pressed ? 1 : 0
                            fade: true
                        }

                        Item {
                            anchors.fill: parent
                            scale: Motion.pressAt(pressSpring.value)

                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius.sm
                                color: Theme.hoverTint
                                opacity: lightSpring.value
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: Theme.radius.sm
                                color: Theme.pressTint
                                opacity: pressSpring.value
                            }
                            Item {
                                id: iconBox

                                x: Theme.space.sm
                                width: Theme.space.lg + Theme.space.xs
                                height: width
                                anchors.verticalCenter: parent.verticalCenter

                                Icon {
                                    anchors.centerIn: parent
                                    visible: row.modelData.icon !== undefined || row.modelData.appIcon === ""
                                    name: row.modelData.icon ?? "apps"
                                    size: parent.width
                                    color: row.ink
                                }
                                Image {
                                    anchors.fill: parent
                                    visible: (row.modelData.appIcon ?? "") !== ""
                                    source: row.modelData.appIcon ? Viewer.fileUrl(row.modelData.appIcon) : ""
                                    sourceSize: Qt.size(width * 2, height * 2)
                                    asynchronous: true
                                    smooth: true
                                }
                            }
                            Text {
                                id: label

                                anchors.left: iconBox.right
                                anchors.leftMargin: Theme.space.sm
                                anchors.right: row.modelData.more ? chevron.left : parent.right
                                anchors.rightMargin: Theme.space.sm
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.modelData.label
                                font: Theme.type.body
                                color: row.ink
                                renderType: Theme.textRenderType
                                elide: Text.ElideRight
                                maximumLineCount: 1
                            }
                            Icon {
                                id: chevron

                                visible: row.modelData.more === true
                                anchors.right: parent.right
                                anchors.rightMargin: Theme.space.xs
                                anchors.verticalCenter: parent.verticalCenter
                                name: "chevron_right"
                                size: Theme.space.lg
                                color: Theme.textMuted
                            }
                        }

                        MouseArea {
                            id: area

                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !row.modelData.inert
                            onEntered: root.current = row.index
                            onExited: {
                                if (root.current === row.index)
                                    root.current = -1;
                            }
                            onClicked: root.activate(row.index)
                        }
                    }
                }
            }
        }
    }

    // El ancho que piden las filas.
    function measure() {
        let w = 0;
        for (let i = 0; i < rows.count; i++) {
            const item = rows.itemAt(i);
            if (item)
                w = Math.max(w, item.naturalW);
        }
        naturalW = w + padding * 2;
    }

    // Para el IPC: el estado en una línea.
    function describe(): string {
        if (!open)
            return "cerrado";
        return `${page} ${targetW}x${targetH} en ${targetX},${targetY} [${current >= 0 ? entries[current].label : "-"}] ${entries.map(e => e.label).join(" | ")}`; // i18n: no
    }
}
