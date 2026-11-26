pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.i18n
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
    readonly property int panelW: Theme.space.xxl * 26
    readonly property int panelH: Theme.space.xxl * 19
    readonly property int sideW: Theme.space.xxl * 7
    readonly property int navH: Theme.hitTarget + Theme.space.md
    readonly property int navGap: Theme.space.xs
    readonly property real navRadius: Theme.innerRadius(Theme.radius.xl, win.pad)
    readonly property string user: Services.Sistema.info.equipo?.usuario || Quickshell.env("USER") || ""

    Spring {
        id: reveal
        objectName: "configuracion.reveal"
        token: win.on ? Motion.smooth : Motion.smoothExit
        to: win.on ? 1 : 0
        // Ya abierta, se relee lo que arranca con la sesión y la ficha del
        // equipo (en otro proceso): nada de trabajo en la entrada.
        onSettled: {
            if (win.on) {
                Services.Inicio.refresh();
                Services.Sistema.refresh();
            }
        }
    }
    readonly property real shown: Math.max(0, Math.min(1, reveal.value))
    onOnChanged: {
        if (on)
            keys.forceActiveFocus();
    }
    Connections {
        target: Configuracion

        function onKeysBack() {
            keys.forceActiveFocus();
        }
    }

    // La selección de la izquierda, en píxeles.
    Spring {
        id: navY
        token: Motion.snappy
        to: Configuracion.sectionIndex * (win.navH + win.navGap)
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

            // Quién: la inicial en un círculo del acento, el usuario y el
            // equipo (Services.Sistema).
            Row {
                id: who

                x: Theme.space.sm
                spacing: Theme.space.md

                Rectangle {
                    width: Theme.hitTarget + Theme.space.sm
                    height: width
                    radius: width / 2
                    color: Theme.accent

                    Text {
                        anchors.centerIn: parent
                        text: win.user.charAt(0).toUpperCase()
                        font: Theme.type.title
                        color: Theme.accentText
                        renderType: Theme.textRenderType
                    }
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Theme.space.xs / 2

                    Text {
                        text: win.user.charAt(0).toUpperCase() + win.user.slice(1)
                        font: Theme.type.body
                        color: Theme.text
                        renderType: Theme.textRenderType
                    }
                    Text {
                        text: Services.Sistema.info.equipo?.nombre ?? I18n.tr("Settings")
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                    }
                }
            }

            Item {
                id: nav

                y: who.height + Theme.space.xl
                width: parent.width
                height: Configuracion.sections.length * (win.navH + win.navGap)

                // La selección: el acento translúcido y una rayita llena a
                // la izquierda, que viajan juntas con `snappy`.
                Item {
                    y: navY.running ? navY.value : Math.round(navY.value)
                    width: parent.width
                    height: win.navH

                    Rectangle {
                        anchors.fill: parent
                        radius: win.navRadius
                        color: Theme.activeFill
                    }
                    Rectangle {
                        x: Theme.space.xs
                        anchors.verticalCenter: parent.verticalCenter
                        width: Theme.space.xs - 1
                        height: Theme.space.lg
                        radius: width / 2
                        color: Theme.accent
                    }
                }

                Repeater {
                    model: Configuracion.sections

                    Pressable {
                        id: item

                        required property var modelData
                        required property int index
                        readonly property bool active: Configuracion.section === modelData.id

                        objectName: `configuracion.${modelData.id}`
                        y: index * (win.navH + win.navGap)
                        width: nav.width
                        height: win.navH
                        radius: win.navRadius
                        padding: 0
                        onClicked: Configuracion.go(item.modelData.id)

                        Row {
                            x: Theme.space.lg
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Theme.space.md

                            Simbolo {
                                anchors.verticalCenter: parent.verticalCenter
                                name: item.modelData.icon
                                filled: item.active
                                color: item.active ? Theme.accent : Theme.textMuted
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: item.modelData.label
                                font: Theme.type.body
                                color: item.active ? Theme.text : Theme.textMuted
                                renderType: Theme.textRenderType
                            }
                        }
                    }
                }
            }

            // El pie: los atajos y el "Acerca de" (la atribución que pide
            // LICENSE, en dos renglones porque la columna es angosta).
            Column {
                x: Theme.space.sm
                width: parent.width - x
                anchors.bottom: parent.bottom
                spacing: Theme.space.sm

                Text {
                    text: I18n.tr("↑ ↓ sections · Esc closes")
                    font: Theme.type.caption
                    color: Theme.textDisabled
                    renderType: Theme.textRenderType
                }
                Text {
                    width: parent.width
                    text: "Lamna · by Ferox (FeroxShark)\nGPL-3.0-or-later" // i18n: no
                    wrapMode: Text.WordWrap
                    font: Theme.type.caption
                    color: Theme.textDisabled
                    renderType: Theme.textRenderType
                }
            }
        }

        // Entre la barra lateral y la sección.
        Rectangle {
            x: side.x + side.width + win.pad
            y: win.pad
            width: 1
            height: parent.height - win.pad * 2
            color: Theme.divider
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
                        anchors.fill: parent
                    }
                }
                Pagina {
                    section: "barra"

                    SeccionBarra {
                        anchors.fill: parent
                    }
                }
                Pagina {
                    section: "comportamiento"

                    SeccionComportamiento {
                        anchors.fill: parent
                    }
                }
                Pagina {
                    section: "pantalla"

                    SeccionPantalla {
                        anchors.fill: parent
                    }
                }
                Pagina {
                    section: "sistema"

                    SeccionSistema {
                        anchors.fill: parent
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
        // La sección, si es una lista que scrollea (todas menos las que
        // entran enteras): la ruedita la maneja WheelScroll, acá abajo.
        readonly property Flickable flick: {
            const c = slot.children[0] ?? null;
            return c && c.flickableDirection !== undefined ? c : null;
        }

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

        // El encabezado: el símbolo de la sección en una baldosa del
        // acento, el título y qué hay acá.
        Rectangle {
            id: badge

            width: Theme.hitTarget + Theme.space.md
            height: width
            radius: Theme.radius.md
            color: Theme.activeFill

            Simbolo {
                anchors.centerIn: parent
                name: page.info?.icon ?? ""
                size: Theme.space.xl
                filled: true
                color: Theme.accent
            }
        }
        Column {
            anchors.left: badge.right
            anchors.leftMargin: Theme.space.md
            anchors.right: parent.right
            anchors.verticalCenter: badge.verticalCenter
            spacing: Theme.space.xs / 2

            Text {
                text: page.info?.label ?? ""
                font: Theme.type.title
                color: Theme.text
                renderType: Theme.textRenderType
            }
            Text {
                width: parent.width
                text: page.info?.detail ?? ""
                font: Theme.type.caption
                color: Theme.textMuted
                renderType: Theme.textRenderType
                elide: Text.ElideRight
            }
        }
        Item {
            id: slot

            y: badge.height + Theme.space.xl
            width: parent.width
            height: parent.height - y
        }

        // La ruedita en toda la página (el encabezado incluido): ui/ScrollSuave,
        // con inercia, bordes que se desvanecen, sin barra y el teclado por
        // el mismo objetivo. El Flickable la deja pasar (sin `interactive`:
        // con el mouse no se arrastra).
        Binding {
            target: page.flick
            property: "interactive"
            value: false
            when: page.flick !== null
        }
        ScrollSuave {
            id: suave

            anchors.fill: parent
            flickable: page.flick
        }
        Connections {
            target: Configuracion

            function onWheelRequested(delta) {
                if (page.active)
                    suave.scrollTo((suave.animating ? suave.objetivo : (page.flick?.contentY ?? 0)) + delta);
            }
        }
    }
}
