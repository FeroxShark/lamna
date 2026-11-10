import QtQuick
import Quickshell.Widgets
import qs.configuracion
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// Una fila del launcher: ícono, nombre y nombre genérico. Las filas están
// instanciadas de antemano (una más que las visibles, fijas, y se reciclan
// al scrollear); cada una muestra el resultado de su índice o se apaga con
// un fade si no hay. El último texto se conserva mientras se apaga, así no
// cambia a vacío a mitad del fade.
Item {
    id: root

    // Índice del resultado que muestra (el que manda picked).
    property int index: 0
    // Fila del índice de Applications, o null si no hay resultado acá.
    property var app: null
    property bool selected: false
    property real radius: Theme.radius.md
    property int pad: Theme.space.sm
    // Tamaño del ícono: el texto arranca después de la columna del ícono.
    property int iconSize: Theme.space.xl

    signal picked(int index)

    // Lo que se muestra: el último app que hubo.
    property var shown: null
    onAppChanged: {
        if (app)
            shown = app;
    }
    // La ruta del ícono se resuelve en el handler y no en un binding: iconOf
    // la guarda en la app la primera vez, y escribir desde un binding hace
    // que Qt lo tome por un binding loop.
    onShownChanged: refreshIcon()
    function refreshIcon() {
        // Un resultado de Services.Buscador (cuenta, emoji, archivo) no
        // tiene ícono de app: va su símbolo o su emoji en la baldosa.
        icon.source = shown && !shown.kind ? Services.Applications.iconOf(shown) : "";
        searching = shown && !shown.kind ? shown.iconPending : false;
    }
    // Applications todavía está buscando el ícono en disco: ni ícono ni
    // genérico hasta que conteste (pasa al arrancar, antes de abrir).
    property bool searching: false
    Connections {
        target: Services.Applications
        function onIconsResolved() {
            root.refreshIcon();
        }
    }
    // Sin ícono que se encuentre, o con uno que no carga: el genérico.
    readonly property bool generic: shown !== null && !searching && (icon.source.toString() === "" || icon.status === Image.Error)

    readonly property bool animating: presence.running || iconFade.running || genericFade.running

    opacity: Math.max(0, Math.min(1, presence.value))
    visible: opacity > 0
    enabled: app !== null

    Spring {
        id: presence
        objectName: "launcher.fila"
        token: root.app ? Motion.snappy : Motion.snappyExit
        to: root.app ? 1 : 0
        fade: true
    }
    // El ícono entra con un fade cuando termina de cargar: nada de pop-in.
    Spring {
        id: iconFade
        token: Motion.snappy
        to: icon.status === Image.Ready ? 1 : 0
        fade: true
    }
    Spring {
        id: genericFade
        token: Motion.snappy
        to: root.generic ? 1 : 0
        fade: true
    }

    Pressable {
        anchors.fill: parent
        radius: root.radius
        padding: 0
        onClicked: root.picked(root.index)

        Item {
            anchors.fill: parent

            IconImage {
                id: icon

                x: root.pad
                y: Math.round((parent.height - height) / 2)
                implicitSize: root.iconSize
                asynchronous: true
                opacity: iconFade.value
            }
            // El genérico: la baldosa con el símbolo de apps, como las
            // filas de la Configuración.
            Rectangle {
                anchors.fill: icon
                radius: Theme.radius.sm
                color: Theme.tile
                opacity: genericFade.value
                visible: opacity > 0

                Simbolo {
                    anchors.centerIn: parent
                    visible: !(root.shown?.glyph)
                    name: root.shown?.symbol ?? "apps"
                    size: root.iconSize - Theme.space.sm
                    color: root.shown?.kind === "calc" || root.shown?.kind === "unidad" ? Theme.accent : Theme.textMuted
                }
                Text {
                    anchors.centerIn: parent
                    visible: !!(root.shown?.glyph)
                    text: root.shown?.glyph ?? ""
                    font.pixelSize: root.iconSize - Theme.space.sm
                    renderType: Theme.textRenderType
                }
            }
            Text {
                id: name

                x: icon.x + icon.width + root.pad
                y: Math.round((parent.height - height) / 2)
                text: root.shown ? root.shown.name : ""
                font: Theme.type.body
                color: Theme.text
                renderType: Theme.textRenderType
                elide: Text.ElideRight
                width: Math.min(implicitWidth, parent.width - x - root.pad)
            }
            Text {
                x: name.x + name.width + root.pad
                y: name.y + name.baselineOffset - baselineOffset
                text: root.shown ? root.shown.generic : ""
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideRight
                width: Math.max(0, parent.width - x - root.pad)
                visible: width > 0
            }
        }
    }
}
