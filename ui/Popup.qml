import QtQuick
import Quickshell
import qs.debug
import qs.motion
import qs.theme

// Vidrio que nace de un item y vuelve a él (SMOOTHNESS §3.2 y §3.4).
//
//     Popup {
//         id: menu
//         origin: boton
//         Column { ... }
//     }
//     Pressable { id: boton; onClicked: menu.toggle() }
//
// Vive en la misma ventana que su origen, como hijo de un item que cubra la
// zona donde puede aparecer; la ventana le deja ese lugar y suma `region` a
// su máscara de input. Está siempre instanciado y en la escena (cerrado es
// opacidad 0), así que abrir es solo mover un resorte: se puede cambiar `open`
// en cualquier frame y la animación se redirige sin saltos. Mientras cierra
// ya no recibe input.
Item {
    id: root

    // Item del que nace. Tiene que estar en la misma ventana.
    required property Item origin
    property bool open: false
    // Lado del origen por el que sale: Qt.BottomEdge, TopEdge, LeftEdge o RightEdge.
    property int edge: Qt.BottomEdge
    // Separación con el origen y con los bordes del padre.
    property real gap: Theme.space.sm
    property real padding: Theme.space.md
    property color material: Theme.material.thick
    property real radius: Theme.radius.lg
    // Cuánto del sólido del modo gamer (0..1): el `solid` de su Surface.
    property real solid: 0
    // Resortes de entrada y de salida.
    property SpringToken token: Motion.smooth
    property SpringToken exitToken: Motion.smoothExit

    // 0 = cerrado, 1 = abierto.
    readonly property real progress: reveal.value
    readonly property bool animating: reveal.running
    // Para la máscara de la ventana: vacía mientras está cerrado.
    readonly property Region region: Region {
        item: root.open ? root : null
    }

    default property alias content: holder.data

    function toggle() {
        open = !open;
    }

    // Recalcula dónde está el origen. Se llama solo al abrir y cuando el
    // origen cambia de tamaño o de lugar dentro de su padre.
    function place() {
        if (!origin || !parent)
            return;
        const t0 = Debug.mark();
        const p = origin.mapToItem(parent, 0, 0);
        _left = p.x;
        _top = p.y;
        Debug.elapsed("Popup.place", t0, objectName); // i18n: no
    }

    function _follow() {
        if (open || animating)
            place();
    }

    // Esquina del origen, en coordenadas del padre.
    property real _left: 0
    property real _top: 0
    readonly property real _centerX: _left + (origin?.width ?? 0) / 2
    readonly property real _centerY: _top + (origin?.height ?? 0) / 2
    readonly property bool _vertical: edge === Qt.TopEdge || edge === Qt.BottomEdge
    // +1 si se aleja del origen hacia abajo o a la derecha.
    readonly property int _direction: edge === Qt.BottomEdge || edge === Qt.RightEdge ? 1 : -1

    function _fit(pos: real, size: real, available: real): real {
        return Math.round(Math.max(gap, Math.min(pos, available - size - gap)));
    }

    implicitWidth: holder.childrenRect.width + padding * 2
    implicitHeight: holder.childrenRect.height + padding * 2
    width: implicitWidth
    height: implicitHeight

    // Posición final, alineada al píxel. El recorrido de la entrada va aparte,
    // en `transform`.
    x: {
        if (_vertical)
            return _fit(_centerX - width / 2, width, parent?.width ?? 0);
        return Math.round(edge === Qt.RightEdge ? _left + (origin?.width ?? 0) + gap : _left - gap - width);
    }
    y: {
        if (!_vertical)
            return _fit(_centerY - height / 2, height, parent?.height ?? 0);
        return Math.round(edge === Qt.BottomEdge ? _top + (origin?.height ?? 0) + gap : _top - gap - height);
    }

    opacity: Math.max(0, Math.min(1, progress))
    enabled: open

    transform: [
        // Crece desde el centro del origen.
        Scale {
            origin.x: root._centerX - root.x
            origin.y: root._centerY - root.y
            xScale: Motion.scaleAt(root.progress)
            yScale: xScale
        },
        // Y arranca corrido hacia él.
        Translate {
            x: root._vertical ? 0 : -root._direction * Motion.offsetAt(root.progress)
            y: root._vertical ? -root._direction * Motion.offsetAt(root.progress) : 0
        }
    ]

    onOpenChanged: {
        if (open)
            place();
    }
    onParentChanged: place()
    Component.onCompleted: place()

    Connections {
        target: root.origin

        // Cerrado y quieto no se ve: no se recalcula por cada frame que se
        // mueve el origen (al abrir, `onOpenChanged` ya lo ubica).
        function onXChanged() { root._follow(); }
        function onYChanged() { root._follow(); }
        function onWidthChanged() { root._follow(); }
        function onHeightChanged() { root._follow(); }
    }

    Spring {
        id: reveal
        objectName: root.objectName ? `Popup ${root.objectName}` : "Popup"
        token: root.open ? root.token : root.exitToken
        to: root.open ? 1 : 0
        fade: true
    }

    Surface {
        anchors.fill: parent
        material: root.material
        radius: root.radius
        solid: root.solid

        Item {
            id: holder

            x: root.padding
            y: root.padding
            width: root.width - root.padding * 2
            height: root.height - root.padding * 2
        }
    }
}
