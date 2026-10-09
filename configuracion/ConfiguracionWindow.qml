pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.motion
import qs.theme
import qs.ui
import qs.maquetas
import qs.services as Services

// La Configuración en un monitor: una capa centrada (namespace
// shell-configuracion, vidrio con blur por la regla ^shell-.*$), mapeada
// desde el arranque, transparente y sin input hasta que Configuracion se
// abre acá (Configuracion.screenName). Es una capa y no una ventana normal:
// el shell tiene un solo app id (shell-mixer, el del mixer) y una segunda
// toplevel caería en sus reglas.
//
// Entra desde el centro con `smooth` (escala Motion.enterScale + fade +
// Motion.enterOffset hacia arriba) y sale con `smoothExit`, sin rebote.
// Interrumpida a mitad, el resorte sigue desde donde está.
//
// A la izquierda las secciones (Configuracion.sections), con una selección
// que viaja con `snappy`; a la derecha la elegida. Todas las secciones
// están instanciadas desde el arranque y se cruzan con un fade `snappy`:
// cambiar de sección no crea nada.
//
// Teclado (OnDemand solo abierta; el foco lo da el HyprlandFocusGrab):
// Esc cierra, flechas arriba y abajo (o Ctrl+Tab) cambian de sección, Tab
// recorre los controles. Click afuera cierra.
PanelWindow {
    id: win

    readonly property bool here: Configuracion.screenName === screen.name
    readonly property bool on: Configuracion.open && here

    readonly property int pad: Theme.space.lg
    readonly property int panelW: Theme.space.xxl * 24
    readonly property int panelH: Theme.space.xxl * 17
    readonly property int sideW: Theme.space.xxl * 6
    readonly property int navH: Theme.hitTarget + Theme.space.sm
    readonly property real navRadius: Theme.innerRadius(Theme.radius.xl, win.pad)

    Spring {
        id: reveal
        objectName: "configuracion.reveal"
        token: win.on ? Motion.smooth : Motion.smoothExit
        to: win.on ? 1 : 0
        // Ya abierta, se relee lo que arranca con la sesión (en otro
        // proceso): nada de trabajo en la entrada.
        onSettled: {
            if (win.on)
                Services.Inicio.refresh();
        }
    }
    readonly property real shown: Math.max(0, Math.min(1, reveal.value))
    onOnChanged: {
        if (on)
            keys.forceActiveFocus();
    }

    // La selección de la izquierda, en píxeles.
    Spring {
        id: navY
        token: Motion.snappy
        to: Configuracion.sectionIndex * win.navH
    }

    Binding {
        target: Configuracion
        property: "animating"
        value: reveal.running || navY.running
        when: win.here
    }
    FrameAnimation {
        property real last: 0
        running: win.here && reveal.running
        onTriggered: {
            Configuracion.maxStep = Math.max(Configuracion.maxStep, Math.abs(reveal.value - last));
            last = reveal.value;
        }
    }

    color: "transparent"
    mask: Region {
        item: win.on ? panel : null
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-configuracion"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: win.on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    implicitWidth: panel.width + Theme.shadowMargin * 2
    implicitHeight: panel.height + Theme.shadowMargin * 2 + Motion.enterOffset

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onCleared: {
            if (win.on) {
                Configuracion.outsideClicks += 1;
                Configuracion.hide();
            }
        }
    }

    Surface {
        id: panel

        x: Theme.shadowMargin
        y: Theme.shadowMargin + Motion.offsetAt(win.shown)
        width: Math.min(win.panelW, win.screen.width - Theme.space.xxl * 2)
        height: Math.min(win.panelH, win.screen.height - Theme.space.xxl * 2)
        opacity: win.shown
        scale: Motion.scaleAt(win.shown)
        visible: opacity > 0
        enabled: win.on
        material: Theme.material.thick
        radius: Theme.radius.xl

        Item {
            id: keys

            focus: true
            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Escape:
                    Configuracion.hide();
                    break;
                case Qt.Key_Up:
                    Configuracion.step(-1);
                    break;
                case Qt.Key_Down:
                    Configuracion.step(1);
                    break;
                case Qt.Key_Tab:
                    if (!(event.modifiers & Qt.ControlModifier))
                        return;
                    Configuracion.step(1);
                    break;
                case Qt.Key_Backtab:
                    if (!(event.modifiers & Qt.ControlModifier))
                        return;
                    Configuracion.step(-1);
                    break;
                default:
                    return;
                }
                event.accepted = true;
            }
        }

        // --- Secciones ----------------------------------------------------

        Item {
            id: side

            x: win.pad
            y: win.pad
            width: win.sideW
            height: parent.height - win.pad * 2

            Text {
                id: title

                x: Theme.space.md
                text: "Configuración"
                font: Theme.type.title
                color: Theme.text
                renderType: Theme.textRenderType
            }

            Item {
                id: nav

                y: title.height + Theme.space.lg
                width: parent.width
                height: Configuracion.sections.length * win.navH

                Rectangle {
                    y: navY.running ? navY.value : Math.round(navY.value)
                    width: parent.width
                    height: win.navH
                    radius: win.navRadius
                    color: Theme.hoverTint
                }

                Repeater {
                    model: Configuracion.sections

                    Pressable {
                        id: item

                        required property var modelData
                        required property int index
                        readonly property bool active: Configuracion.section === modelData.id

                        objectName: `configuracion.${modelData.id}`
                        y: index * win.navH
                        width: nav.width
                        height: win.navH
                        radius: win.navRadius
                        padding: 0
                        onClicked: Configuracion.go(item.modelData.id)

                        Row {
                            x: Theme.space.md
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.space.md

                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: item.modelData.icon
                                color: item.active ? Theme.text : Theme.textMuted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: item.modelData.label
                                font: Theme.type.label
                                color: item.active ? Theme.text : Theme.textMuted
                                renderType: Theme.textRenderType
                            }
                        }
                    }
                }
            }
        }

        // --- La sección elegida -------------------------------------------

        Item {
            id: content

            x: side.x + side.width + win.pad * 2
            y: win.pad
            width: parent.width - x - win.pad * 2
            height: parent.height - win.pad * 2

            Item {
                id: body

                anchors.fill: parent

                Pagina {
                    section: "inicio"

                    SeccionInicio {
                        anchors.fill: parent
                    }
                }
                Pagina {
                    section: "colores"

                    SeccionColores {
                        width: parent.width
                    }
                }
                Pagina {
                    section: "barra"

                    SeccionBarra {
                        width: parent.width
                    }
                }
            }
        }
    }

    // Una sección con su título: siempre instanciada, se cruza con un fade
    // `snappy` (el título también: nada cambia de golpe).
    component Pagina: Item {
        id: page

        property string section
        readonly property var info: Configuracion.sections.find(s => s.id === section) ?? null
        readonly property bool active: Configuracion.section === section
        default property alias body: slot.data

        anchors.fill: parent
        opacity: fade.value
        visible: opacity > 0
        enabled: active

        Spring {
            id: fade
            token: page.active ? Motion.snappy : Motion.snappyExit
            to: page.active ? 1 : 0
            fade: true
        }

        Text {
            id: heading

            text: page.info?.label ?? ""
            font: Theme.type.title
            color: Theme.text
            renderType: Theme.textRenderType
        }
        Text {
            id: lead

            y: heading.height + Theme.space.xs
            width: parent.width
            text: page.info?.detail ?? ""
            font: Theme.type.caption
            color: Theme.textMuted
            renderType: Theme.textRenderType
            wrapMode: Text.Wrap
        }
        Item {
            id: slot

            y: lead.y + lead.height + Theme.space.lg
            width: parent.width
            height: parent.height - y
        }
    }
}
