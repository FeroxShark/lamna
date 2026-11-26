import QtQuick
import Quickshell
import qs.settings
import qs.theme

// Un atajo como tarjeta compacta de la hoja (AtajosWindow): el ícono de la
// acción (el de la app si es una app, un símbolo si no), el nombre corto y las
// teclas como fichas. La descripción larga no está acá: la muestra la hoja
// como tooltip cuando se pasa el mouse (`hovered`).
//
// Se muestra solo si el atajo coincide con la búsqueda (Atajos.hitInfo);
// resalta lo que coincide: tramos del nombre y fichas de teclas. Las tarjetas
// son siempre las mismas: buscar solo las muestra y las oculta.
Item {
    id: root

    // Un elemento de Atajos.entries.
    required property var entry

    readonly property var hit: Shortcuts.hitInfo[entry.keys]
    readonly property bool hovered: hover.hovered
    readonly property string appIcon: entry.app !== "" ? Quickshell.iconPath(entry.app, true) : ""

    visible: hit !== undefined

    // Coincide solo por la descripción (no por el nombre ni las teclas): se
    // avisa con una marca en la esquina y el tooltip la resalta.
    readonly property bool descOnly: hit !== undefined && hit.ranges.length === 0 && !hit.hits.some(h => h) && hit.descRanges.length > 0

    function esc(s: string): string {
        return s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    }
    // `text` con los tramos `r` resaltados (en el acento y en negrita) y, si
    // `dimRest`, lo demás apagado.
    function mark(text: string, r: var, dimRest: bool): string {
        if (r.length === 0)
            return esc(text);
        const rest = s => s === "" ? "" : dimRest ? `<font color="${Theme.textMuted}">${esc(s)}</font>` : esc(s);
        let out = "";
        let pos = 0;
        for (const m of r) {
            out += rest(text.slice(pos, m[0])) + `<font color="${Theme.accent}"><b>${esc(text.slice(m[0], m[1]))}</b></font>`;
            pos = m[1];
        }
        return out + rest(text.slice(pos));
    }
    function nameHtml(): string {
        return mark(entry.name, hit?.ranges ?? [], true);
    }
    // El tooltip: el nombre completo (si el de la tarjeta es corto) y la
    // descripción, con lo buscado resaltado.
    function tipHtml(): string {
        const long = entry.label !== entry.name ? `<b>${esc(entry.label)}</b>` : "";
        const desc = mark(entry.desc, hit?.descRanges ?? [], false);
        return long !== "" && desc !== "" ? `${long}<br>${desc}` : long + desc;
    }

    HoverHandler {
        id: hover
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius.md
        color: root.hovered ? Theme.tile : Theme.card
        Behavior on color {
            ColorAnimation {
                duration: 90
            }
        }
    }

    SymbolIcon {
        visible: root.descOnly
        x: parent.width - width - Theme.space.sm
        y: Theme.space.sm
        name: "notes"
        size: 14
        color: Theme.accent
    }

    // El ícono, en una baldosa.
    Rectangle {
        id: tile

        x: Theme.space.sm
        anchors.verticalCenter: parent.verticalCenter
        width: parent.height - Theme.space.sm * 2
        height: width
        radius: Theme.radius.sm
        color: Theme.tile

        Image {
            anchors.centerIn: parent
            width: parent.width * 0.62
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: root.appIcon
            visible: root.appIcon !== ""
            asynchronous: true
            smooth: true
        }
        SymbolIcon {
            anchors.centerIn: parent
            visible: root.appIcon === ""
            name: root.entry.icon
            size: Math.round(parent.width * 0.58)
            color: Theme.text
        }
    }

    Column {
        x: tile.x + tile.width + Theme.space.sm + 2
        width: parent.width - x - Theme.space.sm
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5

        Text {
            width: parent.width
            text: root.nameHtml()
            textFormat: Text.StyledText
            font: Theme.type.bodyStrong
            color: Theme.text
            renderType: Theme.textRenderType
            elide: Text.ElideRight
        }

        Row {
            spacing: 3

            Repeater {
                model: root.entry.chips

                Rectangle {
                    id: cap

                    required property string modelData
                    required property int index
                    readonly property bool last: index === root.entry.chips.length - 1
                    readonly property bool lit: root.hit?.hits[index] ?? false

                    height: 20
                    width: Math.max(height, capText.implicitWidth + Theme.space.sm)
                    radius: Theme.radius.xs - 1
                    color: lit ? Theme.alpha(Theme.accent, 0.3) : Theme.tile

                    Text {
                        id: capText

                        anchors.centerIn: parent
                        text: cap.modelData
                        font: Theme.type.label
                        color: cap.lit || cap.last ? Theme.text : Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }
}
