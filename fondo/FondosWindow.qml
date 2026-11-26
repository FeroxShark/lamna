pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs.configuracion
import qs.i18n
import qs.motion
import qs.theme
import qs.ui

// La vista del selector de fondos en un monitor: una capa (namespace
// shell-fondos, con el blur de ^shell-.*$) centrada, mapeada desde el
// arranque, transparente y sin input hasta que Fondos se abre acá
// (Fondos.screenName). Entra con fade más escala 0,96 → 1 (`gentle`), sale
// con `gentleExit`.
//
// La tira: un Repeater sobre Fondos.model, con todas las miniaturas
// instanciadas (son 25, livianas: el caché ya está decodificado), y un solo
// resorte `smooth` (`scroll`, en imágenes) del que sale toda la geometría:
// cada miniatura mide, se corre y se atenúa según su distancia a la
// elegida, así la grande se transforma de a poco mientras viaja, el hueco
// entre vecinas se conserva en todo momento, y las que llegan al borde se
// desvanecen en vez de cortarse. Navegar es mover `to`: nada se encola.
//
// Teclado (OnDemand solo abierta; el foco lo da el HyprlandFocusGrab):
// flechas, Home/End, Enter (a todos), Shift+Enter (solo acá), Esc. Click
// afuera cierra con el mismo grab del launcher; click en una miniatura la
// elige, doble click la aplica a todos. La ruedita y el touchpad navegan.
//
// Centrada debajo del panel, una píldora de vidrio con el ícono shuffle: el
// fondo aleatorio (Aleatorio). El click la despliega hacia los costados en
// una fila de chips 5m, 15m, 30m, 1h, 3h y Off; elegir uno cambia el
// intervalo y la vuelve a plegar. Con el aleatorio prendido, el ícono va
// relleno y del color del acento. La ventana deja lugar arriba y abajo para
// que el panel siga centrado.
PanelWindow {
    id: win

    readonly property bool here: Fondos.screenName === screen.name
    readonly property bool on: Fondos.open && here
    readonly property real pad: Theme.space.md
    readonly property real captionH: Theme.space.xl

    // La píldora del aleatorio: alto fijo (el botón más su margen), ancho
    // de círculo plegada y de fila de chips desplegada.
    readonly property real pillPad: Theme.space.xs
    readonly property real pillH: Theme.hitTarget + pillPad * 2
    readonly property real pillOpenW: pillH + Aleatorio.modos.length * (Theme.hitTarget + pillPad)
    readonly property real contentW: Math.max(panel.width, pillOpenW)
    readonly property real extraH: pillH + Theme.space.sm

    Spring {
        id: reveal
        objectName: "fondos." + win.screen.name
        token: win.on ? Motion.gentle : Motion.gentleExit
        to: win.on ? 1 : 0
        fade: true
    }
    // La posición de la tira, en imágenes: 0 = la primera centrada.
    Spring {
        id: scroll
        objectName: "fondos.scroll"
        token: Motion.smooth
        to: Fondos.selected
    }
    // Al abrir acá la tira ya está en la elegida: no viene scrolleando de
    // la vez anterior.
    Connections {
        target: Fondos

        function onOpenChanged() {
            if (Fondos.open && win.here)
                scroll.jump(Fondos.selected);
        }
    }

    // La píldora del aleatorio, desplegada (1) o plegada (0).
    Spring {
        id: pillOpen
        objectName: "fondos.aleatorio"
        token: Motion.smooth
        to: pill.expanded ? 1 : 0
        fade: true
    }
    onOnChanged: {
        if (!on)
            pill.expanded = false;
    }

    Binding {
        target: Fondos
        property: "animating"
        value: reveal.running || scroll.running || pillOpen.running
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && reveal.running
        onTriggered: {
            Fondos.maxStep = Math.max(Fondos.maxStep, Math.abs(reveal.value - last));
            last = reveal.value;
        }
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null

        Region {
            item: win.on ? pill : null
        }
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-fondos"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: contentW + Theme.shadowMargin * 2
    implicitHeight: panel.height + extraH * 2 + Theme.shadowMargin * 2 + Motion.enterOffset

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onActiveChanged: console.log(`grab fondos ${win.screen.name}: ${active ? "activo" : "inactivo"}`) // i18n: no
        onCleared: {
            console.log(`grab fondos ${win.screen.name}: cleared (click afuera o foco perdido)`);
            if (win.on) {
                Fondos.outsideClicks += 1;
                Fondos.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin + (win.contentW - width) / 2
        y: Theme.shadowMargin + win.extraH + Motion.offsetAt(reveal.value)
        width: Math.min(Fondos.panelW, win.screen.width - Theme.space.xxl * 2)
        height: Fondos.bigH + win.pad * 2 + win.captionH
        opacity: Math.max(0, Math.min(1, reveal.value))
        scale: Motion.scaleAt(reveal.value)
        visible: opacity > 0
        enabled: win.on
        focus: true
        material: Theme.material.thick
        radius: Theme.radius.xl

        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Right:
            case Qt.Key_Down:
            case Qt.Key_Tab:
                Fondos.next();
                break;
            case Qt.Key_Left:
            case Qt.Key_Up:
            case Qt.Key_Backtab:
                Fondos.prev();
                break;
            case Qt.Key_Home:
                Fondos.first();
                break;
            case Qt.Key_End:
                Fondos.last();
                break;
            case Qt.Key_Return:
            case Qt.Key_Enter:
                Fondos.apply((event.modifiers & Qt.ShiftModifier) !== 0);
                break;
            case Qt.Key_Escape:
                Fondos.hide();
                break;
            default:
                return;
            }
            event.accepted = true;
        }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                if (event.pixelDelta.x !== 0 || event.pixelDelta.y !== 0)
                    Fondos.wheel((event.pixelDelta.y + event.pixelDelta.x) / Fondos.pitch);
                else
                    Fondos.wheel((event.angleDelta.y + event.angleDelta.x) / 120);
            }
        }

        Item {
            id: strip

            x: win.pad
            y: win.pad
            width: panel.width - win.pad * 2
            height: Fondos.bigH
            clip: true

            // Hasta dónde llega una miniatura entera (en imágenes desde el
            // centro); de ahí en más se desvanece en una imagen.
            readonly property real visibleHalf: (width / 2 - Fondos.bigW / 2) / Fondos.pitch
            readonly property real thumbRadius: Theme.innerRadius(panel.radius, win.pad)

            Repeater {
                model: Fondos.model

                delegate: Item {
                    id: thumb

                    required property int index
                    required property string path
                    required property string thumbPath
                    required property string name

                    // Distancia a la elegida (en imágenes) y cuán elegida
                    // es (1 en el centro, 0 a una imagen de distancia).
                    readonly property real d: index - scroll.value
                    readonly property real near: Math.max(0, 1 - Math.abs(d))
                    readonly property real w: Fondos.thumbW + (Fondos.bigW - Fondos.thumbW) * near
                    readonly property real h: Fondos.thumbH + (Fondos.bigH - Fondos.thumbH) * near
                    readonly property real center: strip.width / 2 + d * Fondos.pitch + (Fondos.bigW - Fondos.thumbW) / 2 * Math.max(-1, Math.min(1, d))

                    x: center - w / 2
                    y: (strip.height - h) / 2
                    width: w
                    height: h
                    opacity: Math.max(0, Math.min(1, strip.visibleHalf - Math.abs(d)))
                    visible: opacity > 0

                    ClippingRectangle {
                        anchors.fill: parent
                        radius: strip.thumbRadius
                        color: Theme.track

                        Image {
                            id: image

                            anchors.fill: parent
                            // Con miniatura, la del caché; sin ella, el
                            // original achicado al tamaño del caché.
                            source: thumb.thumbPath ? "file://" + thumb.thumbPath : (thumb.path ? "file://" + thumb.path : "")
                            sourceSize: Qt.size(Fondos.cacheW, Fondos.cacheH)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            mipmap: true
                            opacity: loadFade.value

                            Spring {
                                id: loadFade
                                token: Motion.snappy
                                to: image.status === Image.Ready ? 1 : 0
                                fade: true
                            }
                        }

                        Rectangle {
                            anchors.fill: parent
                            color: Theme.hoverTint
                            opacity: hoverFade.value
                        }
                    }

                    // El anillo de la elegida acompaña la transformación.
                    Rectangle {
                        anchors.fill: parent
                        radius: strip.thumbRadius
                        color: "transparent"
                        border.color: Theme.accent
                        border.width: Theme.focusWidth
                        opacity: thumb.near
                    }

                    Spring {
                        id: hoverFade
                        token: hover.hovered ? Motion.snappy : Motion.hoverLeave
                        to: hover.hovered ? 1 : 0
                        fade: true
                    }
                    HoverHandler {
                        id: hover
                    }
                    TapHandler {
                        onTapped: Fondos.select(thumb.index)
                        onDoubleTapped: Fondos.apply(false)
                    }
                }
            }
        }

        // El nombre de la elegida y su lugar en la lista, en crossfade
        // entre dos textos: nunca cambia en seco.
        Item {
            id: caption

            x: win.pad
            y: win.pad + strip.height
            width: strip.width
            height: win.captionH

            readonly property string text: Fondos.current ? `${Fondos.current.name}  ·  ${Fondos.selected + 1} / ${Fondos.count}` : (Fondos.scanning ? I18n.tr("Looking for wallpapers…") : I18n.tr("No wallpapers in {dir}", { dir: Fondo.wallpapersDir }))
            property bool flip: false
            onTextChanged: {
                if (flip)
                    capA.text = text;
                else
                    capB.text = text;
                flip = !flip;
            }

            component Caption: Text {
                id: cap

                anchors.centerIn: parent
                font: Theme.type.label
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideMiddle
                width: Math.min(implicitWidth, parent.width)
                horizontalAlignment: Text.AlignHCenter
                opacity: fade.value
                property bool shown: false
                readonly property Spring fade: Spring {
                    token: Motion.snappy
                    to: cap.shown ? 1 : 0
                    fade: true
                }
            }
            Caption {
                id: capA
                shown: !caption.flip
            }
            Caption {
                id: capB
                shown: caption.flip
            }
            Component.onCompleted: {
                capA.text = text;
                flip = true;
            }
        }
    }

    // El fondo aleatorio: la píldora centrada debajo del panel. Plegada es un
    // círculo con el ícono; desplegada, una fila de chips que crece hacia los
    // dos lados. Es de tamaño explícito y recorta (nada se relayoutea por
    // frame), y nace con el mismo fade, escala y desvío que el panel.
    Surface {
        id: pill

        property bool expanded: false

        x: panel.x + (panel.width - width) / 2
        y: panel.y + panel.height + Theme.space.sm
        width: win.pillH + (win.pillOpenW - win.pillH) * Math.max(0, Math.min(1, pillOpen.value))
        height: win.pillH
        opacity: panel.opacity
        scale: panel.scale
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.thick
        radius: height / 2
        outline: Theme.outline
        sheen: Theme.sheen

        Item {
            anchors.fill: parent
            clip: true

            Pressable {
                id: shuffleButton

                objectName: "fondos.aleatorio.boton"
                x: win.pillPad
                y: win.pillPad
                width: Theme.hitTarget
                height: Theme.hitTarget
                radius: height / 2
                padding: 0
                onClicked: pill.expanded = !pill.expanded

                Simbolo {
                    anchors.centerIn: parent
                    name: "shuffle"
                    filled: Aleatorio.activo
                    color: Aleatorio.activo ? Theme.accent : Theme.text
                }
            }

            Repeater {
                model: Aleatorio.modos

                delegate: Pressable {
                    id: chip

                    required property int index
                    required property string modelData
                    readonly property bool selected: Aleatorio.modo === modelData

                    objectName: `fondos.aleatorio.${modelData}`
                    x: win.pillH + index * (Theme.hitTarget + win.pillPad)
                    y: win.pillPad
                    width: Theme.hitTarget
                    height: Theme.hitTarget
                    radius: height / 2
                    padding: 0
                    opacity: Math.max(0, Math.min(1, pillOpen.value))
                    enabled: pill.expanded
                    onClicked: {
                        Aleatorio.poner(modelData);
                        pill.expanded = false;
                    }

                    Spring {
                        id: sel
                        token: Motion.snappy
                        to: chip.selected ? 1 : 0
                        fade: true
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: chip.radius
                        color: Theme.tile
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: chip.radius
                        color: Theme.accent
                        opacity: sel.value
                    }
                    Text {
                        anchors.centerIn: parent
                        text: chip.modelData === "off" ? I18n.tr("Off") : chip.modelData
                        font: Theme.type.label
                        color: Theme.mix(Theme.text, Theme.accentText, sel.value)
                        renderType: Theme.textRenderType
                    }
                }
            }
        }
    }
}
