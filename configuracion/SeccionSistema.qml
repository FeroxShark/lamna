pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.motion
import qs.theme
import qs.services as Services

// "Sistema": la ficha del equipo, como el "Acerca de" de Windows
// (Services.Sistema, que la lee en otro proceso al abrir la Configuración).
// Solo lectura. Arriba el equipo con el SO y el tiempo encendido; después
// el hardware en baldosas (CPU, GPU, memoria con su barra), los discos con
// su uso, los monitores y el software. Las barras se llenan con `smooth`
// desde donde estaban: releer no las hace saltar.
Flickable {
    id: root

    readonly property var info: Services.Sistema.info
    // De `info` y no de Services.Sistema.loaded: el orden en que se
    // actualizan dos bindings no está garantizado.
    readonly property bool loaded: info.software !== undefined
    readonly property var gpu0: (info.gpu ?? [])[0] ?? null
    readonly property int tileGap: Theme.space.md

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        // --- El equipo --------------------------------------------------

        Rectangle {
            width: column.width
            height: hero.implicitHeight + Theme.space.lg * 2
            radius: Theme.radius.md
            color: Theme.card

            Row {
                id: hero

                x: Theme.space.lg
                anchors.verticalCenter: parent.verticalCenter
                spacing: Theme.space.lg

                Rectangle {
                    width: Theme.hitTarget * 2
                    height: width
                    radius: Theme.radius.md
                    color: Theme.activeFill

                    Simbolo {
                        anchors.centerIn: parent
                        name: "desktop_windows"
                        size: Theme.space.xxl
                        filled: true
                        color: Theme.accent
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.space.xs

                    Text {
                        text: root.info.equipo?.nombre ?? "…"
                        font: Theme.type.title
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    Text {
                        text: [root.info.software?.so ?? "", root.info.equipo?.placa ?? ""].filter(t => t !== "").join(" · ")
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                    Text {
                        text: root.loaded ? I18n.tr("Up for {time}", { time: Services.Sistema.duration(root.info.software.encendido) }) : I18n.tr("Reading…")
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                }
            }
        }

        // --- Hardware ---------------------------------------------------

        Column {
            width: column.width
            spacing: Theme.space.sm

            Encabezado {
                text: I18n.tr("Hardware")
            }
            Row {
                spacing: root.tileGap

                Baldosa {
                    symbol: "memory"
                    title: I18n.tr("Processor")
                    value: root.info.cpu?.modelo ?? "…"
                    detail: root.loaded ? I18n.tr("{cores} cores · {threads} threads", { cores: root.info.cpu.nucleos, threads: root.info.cpu.hilos }) + (root.info.cpu.ghz ? " · " + I18n.tr("up to {ghz} GHz", { ghz: I18n.number(root.info.cpu.ghz, 1) }) : "") : ""
                }
                Baldosa {
                    symbol: "developer_board"
                    title: I18n.tr("Graphics")
                    value: root.gpu0?.modelo ?? (root.loaded ? I18n.tr("No data") : "…")
                    detail: root.gpu0 ? `${Services.Sistema.bytes(root.gpu0.vram)} · driver ${root.gpu0.driver}` : "" // i18n: no
                }
                Baldosa {
                    symbol: "memory_alt"
                    title: I18n.tr("Memory")
                    value: root.loaded ? `${Services.Sistema.bytes(root.info.memoria.total)}` : "…"
                    detail: root.loaded ? I18n.tr("{used} in use", { used: Services.Sistema.bytes(root.info.memoria.usada) }) : ""
                    level: root.loaded && root.info.memoria.total > 0 ? root.info.memoria.usada / root.info.memoria.total : -1
                }
            }
        }

        // --- Discos -----------------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Storage")
            visible: (root.info.discos ?? []).length > 0

            Repeater {
                model: (root.info.discos ?? []).length

                Fila {
                    id: disk

                    required property int index
                    readonly property var d: root.info.discos[index] ?? null

                    width: column.width
                    divider: index > 0
                    symbol: d?.tipo === "HDD" ? "hard_drive" : "hard_disk"
                    name: d ? `${d.punto}${d.modelo ? ` · ${d.modelo}` : ""}` : ""
                    detail: d ? [I18n.tr("{free} free of {total}", { free: Services.Sistema.bytes(d.total - d.usado), total: Services.Sistema.bytes(d.total) }), d.tipo, d.sistema].filter(t => t).join(" · ") : ""

                    Barra {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.space.xxl * 4
                        level: disk.d && disk.d.total > 0 ? disk.d.usado / disk.d.total : 0
                    }
                }
            }
        }

        // --- Monitores --------------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Displays")
            visible: (root.info.monitores ?? []).length > 0

            Repeater {
                model: (root.info.monitores ?? []).length

                Fila {
                    required property int index
                    readonly property var m: root.info.monitores[index] ?? null

                    width: column.width
                    divider: index > 0
                    symbol: m?.vertical ? "stay_current_portrait" : "monitor"
                    name: m ? [m.marca, m.modelo].filter(t => t).join(" ") : ""
                    detail: m ? `${m.ancho} × ${m.alto} · ${m.hz} Hz${m.vrr ? " · VRR" : ""}${m.vertical ? " · " + I18n.tr("portrait") : ""}` : ""
                    status: m?.salida ?? ""
                }
            }
        }

        // --- Software ---------------------------------------------------

        Tarjeta {
            width: column.width
            title: I18n.tr("Software")

            Fila {
                width: column.width
                symbol: "terminal"
                name: "Kernel" // i18n: no
                status: root.info.software?.kernel ?? "…"
            }
            Fila {
                width: column.width
                divider: true
                symbol: "dashboard"
                name: "Hyprland" // i18n: no
                status: root.info.software?.hyprland ?? "…"
            }
            Fila {
                width: column.width
                divider: true
                symbol: "layers"
                name: "Quickshell" // i18n: no
                status: root.info.software?.quickshell ?? "…"
            }
            Fila {
                width: column.width
                divider: true
                symbol: "person"
                name: I18n.tr("User")
                status: root.info.equipo?.usuario ?? "…"
            }
        }
    }

    component Encabezado: Text {
        x: Theme.space.xs
        font: Theme.type.label
        color: Theme.textMuted
        renderType: Theme.textRenderType
    }

    // Una baldosa de hardware: símbolo, qué es, el modelo y un detalle;
    // con `level` (0..1), una barra de uso abajo.
    component Baldosa: Rectangle {
        id: tile

        property string symbol
        property string title
        property string value
        property string detail
        property real level: -1

        width: (column.width - root.tileGap * 2) / 3
        height: Theme.hitTarget * 4
        radius: Theme.radius.md
        color: Theme.card

        Column {
            x: Theme.space.lg
            y: Theme.space.lg
            width: parent.width - Theme.space.lg * 2
            spacing: Theme.space.xs

            Row {
                spacing: Theme.space.sm

                Simbolo {
                    anchors.verticalCenter: parent.verticalCenter
                    name: tile.symbol
                    size: Theme.space.lg + Theme.space.xs
                    color: Theme.accent
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: tile.title
                    font: Theme.type.caption
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                }
            }
            Item {
                width: 1
                height: Theme.space.xs
            }
            Text {
                width: parent.width
                text: tile.value
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Text {
                width: parent.width
                text: tile.detail
                visible: text !== ""
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
        Barra {
            x: Theme.space.lg
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Theme.space.lg
            width: parent.width - Theme.space.lg * 2
            level: Math.max(0, tile.level)
            visible: tile.level >= 0
        }
    }

    // Una barra de uso: el riel y lo usado con el acento (con Theme.warning
    // pasando el 90 %). Se llena con un resorte `smooth` (fuera de todo
    // Layout: el ancho de un Rectangle suelto no relayoutea nada).
    component Barra: Item {
        id: bar

        property real level: 0

        height: Theme.space.xs + Theme.space.xs / 2

        Spring {
            id: fillTo
            token: Motion.smooth
            to: bar.level
        }

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Theme.track
        }
        Rectangle {
            width: Math.max(height, parent.width * Math.max(0, Math.min(1, fillTo.value)))
            height: parent.height
            radius: height / 2
            color: bar.level > 0.9 ? Theme.warning : Theme.accent
            visible: fillTo.value > 0
        }
    }
}
