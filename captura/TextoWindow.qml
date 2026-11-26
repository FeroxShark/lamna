pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.i18n
import qs.motion
import qs.services as Services
import qs.theme
import qs.ui

// La ventanita del click derecho del selector de capturas, en un monitor: el
// texto que leyó tesseract (seleccionable, para copiar una parte con Ctrl+C) y
// "Copiar todo". Nace de la zona elegida (Captura.textoRect) y vuelve a ella.
//
// Es un Popup en una capa a pantalla completa (namespace shell-captura-texto,
// con el vidrio de ^shell-.*$), mapeada desde el arranque, transparente y sin
// input ni foco hasta abrirse: la máscara es solo la ventanita, así un click
// afuera llega a la app de abajo y el HyprlandFocusGrab la cierra. Esc también.
// Tamaño fijo (el texto scrollea adentro): nada cambia de tamaño al llegar.
// Se abre al soltar el click, mientras tesseract lee ("Leyendo…"), y el aviso,
// el texto o "No se encontró texto" entran por crossfade.
PanelWindow {
    id: win

    required property Captura captura

    readonly property bool on: captura.textoOpen && captura.textoOutput === outputName
    // El nombre de la salida, aparte: leer `screen` dentro de `visible` es un
    // binding loop (la ventana renotifica `screen` al mapearse).
    readonly property string outputName: screen?.name ?? ""
    readonly property string state: captura.textoState
    readonly property bool ready: state === "listo"

    readonly property int gap: Theme.space.sm
    readonly property int bodyW: Theme.space.xxl * 12
    readonly property int bodyH: Theme.space.xxl * 7
    readonly property int footH: Theme.hitTarget

    visible: on || !Services.Clients.fullscreenOn(outputName)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "shell-captura-texto"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: on ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: popup.region

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    HyprlandFocusGrab {
        windows: [win]
        active: win.on
        onCleared: {
            if (win.on)
                win.captura.closeText();
        }
    }

    onOnChanged: {
        if (on)
            stage.forceActiveFocus();
        copiedTimer.stop();
        copied.to = 0;
    }

    // Qué se ve en el cuerpo: el texto, "Leyendo…" o el aviso.
    Spring { id: textFade; token: Motion.snappy; to: win.state === "listo" ? 1 : 0; fade: true }
    Spring { id: readingFade; token: Motion.snappy; to: win.state === "leyendo" ? 1 : 0; fade: true }
    Spring { id: noticeFade; token: Motion.snappy; to: win.state === "vacio" || win.state === "error" ? 1 : 0; fade: true }
    // "Copiar todo" ↔ "Copiado": un instante después de apretarlo.
    Spring { id: copied; token: Motion.snappy; to: 0; fade: true }
    Timer {
        id: copiedTimer
        interval: Motion.scaled(Motion.copiedHoldMs)
        onTriggered: copied.to = 0
    }

    function copyAll() {
        if (!ready)
            return;
        captura.copyAllText();
        copied.to = 1;
        copiedTimer.restart();
    }

    Item {
        id: stage

        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: win.captura.closeText()
        Keys.onPressed: event => {
            if (event.matches(StandardKey.Copy)) {
                win.copyAll();
                event.accepted = true;
            }
        }

        // La zona elegida, local a esta ventana. Si no entra la ventanita ni
        // abajo ni arriba (una zona enorme, el monitor entero), nace de una raya
        // en la parte baja de la zona, adentro.
        readonly property rect zone: Qt.rect(win.captura.textoRect.x - (win.screen?.x ?? 0), win.captura.textoRect.y - (win.screen?.y ?? 0), win.captura.textoRect.width, win.captura.textoRect.height)
        readonly property real need: popup.height + win.gap * 2
        readonly property bool below: height - (zone.y + zone.height) >= need
        readonly property bool above: zone.y >= need

        Item {
            id: origin

            x: stage.zone.x
            y: stage.below || stage.above ? stage.zone.y : stage.zone.y + stage.zone.height - stage.need - win.gap
            width: stage.zone.width
            height: stage.below || stage.above ? stage.zone.height : 0
        }

        Popup {
            id: popup
            objectName: "captura.texto"

            origin: origin
            open: win.on
            edge: !stage.below && stage.above ? Qt.TopEdge : Qt.BottomEdge
            gap: win.gap
            padding: Theme.space.md
            radius: Theme.radius.lg
            material: Theme.material.thick

            Item {
                width: win.bodyW
                height: win.bodyH

                Flickable {
                    id: flick

                    width: parent.width
                    height: parent.height - win.footH - win.gap
                    contentWidth: width
                    contentHeight: edit.height
                    interactive: false
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    TextEdit {
                        id: edit

                        width: flick.width
                        text: win.captura.lastText
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        font: Theme.type.body
                        color: Theme.text
                        renderType: Theme.textRenderType
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.accentText
                        opacity: textFade.value
                        // Ctrl+C con una parte elegida copia esa parte; sin nada
                        // elegido, todo.
                        Keys.onPressed: event => {
                            if (!event.matches(StandardKey.Copy))
                                return;
                            if (edit.selectedText === "")
                                win.copyAll();
                            else
                                edit.copy();
                            event.accepted = true;
                        }
                    }

                    WheelScroll {
                        flickable: flick
                    }
                }

                Text {
                    anchors.fill: flick
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.tr("Reading…")
                    font: Theme.type.body
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    opacity: readingFade.value
                }
                Text {
                    anchors.fill: flick
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    // Lo que vea el que lee, nunca el aviso viejo: el texto no
                    // cambia mientras se desvanece porque `state` cambia junto.
                    text: win.state === "error" ? I18n.tr("Could not read text.") : I18n.tr("No text found.\nTry a tighter area around the letters.")
                    font: Theme.type.body
                    color: Theme.textMuted
                    renderType: Theme.textRenderType
                    opacity: noticeFade.value
                }

                Item {
                    y: parent.height - win.footH
                    width: parent.width
                    height: win.footH

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("All text is already copied")
                        font: Theme.type.caption
                        color: Theme.textMuted
                        renderType: Theme.textRenderType
                        opacity: textFade.value
                    }

                    Pressable {
                        id: copyButton

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        padding: Theme.space.md
                        radius: Theme.radius.sm
                        enabled: win.ready
                        opacity: textFade.value
                        onClicked: win.copyAll()

                        Item {
                            anchors.centerIn: parent
                            // El ancho es el de la palabra más larga: no se mueve al cambiar.
                            implicitWidth: Math.max(allLabel.implicitWidth, doneLabel.implicitWidth)
                            implicitHeight: allLabel.implicitHeight
                            width: implicitWidth
                            height: implicitHeight

                            Text {
                                id: allLabel

                                anchors.centerIn: parent
                                text: I18n.tr("Copy all")
                                font: Theme.type.labelStrong
                                color: Theme.text
                                renderType: Theme.textRenderType
                                opacity: 1 - copied.value
                            }
                            Text {
                                id: doneLabel

                                anchors.centerIn: parent
                                text: I18n.tr("Copied")
                                font: Theme.type.labelStrong
                                color: Theme.text
                                renderType: Theme.textRenderType
                                opacity: copied.value
                            }
                        }
                    }
                }
            }
        }
    }
}
