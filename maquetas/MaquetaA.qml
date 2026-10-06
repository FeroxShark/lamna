import QtQuick
import qs.motion
import qs.theme
import qs.ui
import qs.launcher
import qs.services as Services

// Maqueta A: píldora arriba que crece a barra, una por monitor.
//
// En reposo, una píldora de vidrio fino pegada al borde de arriba, al
// centro, con los workspaces de ese monitor (puntos para los ocupados, el
// activo como píldora de acento). En el monitor principal lleva además la
// hora y la fecha, y al pasar el mouse el mismo vidrio se estira hacia los
// dos lados hasta ser una barra flotante, y se espesa; los controles ya
// están en su lugar y el vidrio los va descubriendo. En los laterales no se
// revela: solo los workspaces. El alto es el mismo en todas, así la reserva
// es igual y las ventanas quedan alineadas entre pantallas.
//
// En el principal, además, la pastilla es el launcher: al abrirlo
// (Launcher.open) el mismo vidrio crece hacia abajo y a los costados hasta
// ser el panel del buscador, y el reloj y los workspaces se apagan mientras
// aparecen el campo y la lista; al cerrar vuelve a la pastilla. La ventana
// ya tiene el alto del launcher abierto, así que abrir es solo mover
// resortes.
MaquetaWindow {
    id: root

    edge: Qt.TopEdge
    // Monitor principal: con reloj y reveal. Laterales: solo workspaces.
    property bool main: true
    expands: main

    // Relleno de la barra a los costados de los controles.
    readonly property int pad: Theme.space.sm
    // Relleno de la píldora arriba y abajo del reloj.
    readonly property int padV: Theme.space.sm
    // Relleno de la píldora en reposo, a los costados.
    readonly property int restPad: Theme.space.lg
    // Separación entre los workspaces y el reloj.
    readonly property int wsGap: Theme.space.sm
    // Separación mínima entre lo de reposo y cada grupo de controles.
    readonly property int gap: Theme.space.xl

    // Workspaces a mostrar. `wsOverride` reemplaza los reales (para el
    // wsspam de Maquetas); null = los de Hyprland.
    property var wsOverride: null
    readonly property var ws: wsOverride ?? Services.Workspaces.of(root.screen.name)

    // --- Launcher (solo en el principal) ----------------------------------

    readonly property bool launcherOn: main && shown && Launcher.open
    readonly property int launcherW: Theme.space.xxl * 18
    // 0 = pastilla, 1 = panel del launcher. Puede pasarse de 1 por el rebote.
    readonly property real lProgress: launcherSpring.value
    readonly property real lFade: Math.max(0, Math.min(1, Motion.reducedMotion ? launcherFade.value : lProgress))
    readonly property bool launcherAnimating: launcherSpring.running || launcherFade.running || launcherPanel.animating

    Spring {
        id: launcherSpring
        objectName: "launcher"
        token: root.launcherOn ? Motion.smooth : Motion.smoothExit
        to: root.launcherOn ? 1 : 0
    }
    Spring {
        id: launcherFade
        token: launcherSpring.token
        to: launcherSpring.to
        fade: true
    }
    held: launcherOn
    heldZone: edgeRect(launcherW, edgeGap + launcherPanel.implicitHeight)
    extraAnimating: launcherAnimating

    // Le avisa al estado si hay algo moviéndose y mide el salto más grande
    // de progreso entre dos frames (para `launcher status` y el checklist).
    // Con reducedMotion el resorte que mueve salta al destino a propósito:
    // ahí lo que se ve es el fade, y es eso lo que se mide.
    Binding {
        target: Launcher
        property: "animating"
        value: root.launcherAnimating
        when: root.main
    }
    FrameAnimation {
        property real last: 0

        running: root.main && root.launcherAnimating
        onTriggered: {
            Launcher.maxStep = Math.max(Launcher.maxStep, Math.abs(root.lFade - last));
            last = root.lFade;
        }
    }

    // Lo que se mide pasa por un resorte: si cambia la fuente o la fecha, la
    // píldora se acomoda en vez de saltar. El ancho de los workspaces ya
    // viene por resorte.
    Spring {
        id: clockW
        token: Motion.smooth
        to: clock.implicitWidth
    }
    Spring {
        id: clockH
        token: Motion.smooth
        to: clock.implicitHeight
    }
    Spring {
        id: sideW
        token: Motion.smooth
        to: Math.max(left.implicitWidth, right.implicitWidth)
    }

    readonly property real restW: restPad * 2 + workspaces.implicitWidth + (main ? wsGap + clockW.value : 0)
    // Lo que la barra se estira a cada lado al revelarse: un grupo de
    // controles con su aire.
    readonly property real ext: main ? pad + sideW.value + gap - restPad : 0
    readonly property real openW: restW + ext * 2
    // Un solo alto, en reposo y revelada, en todos los monitores: el del
    // reloj con su aire, y nunca menos que un control. En los laterales el
    // reloj no se ve pero se mide igual.
    readonly property real barH: Math.max(clockH.value + padV * 2, Theme.hitTarget)
    // Borde izquierdo de la píldora en reposo.
    readonly property real restX: (width - restW) / 2

    restExtent: barH
    openExtent: barH
    restZone: edgeRect(restW, edgeGap + barH)
    openZone: edgeRect(openW + slack * 2, edgeGap + barH + slack)

    // De borde a borde: así la ventana no cambia de tamaño cada vez que
    // aparece o se va un workspace (eso es un reconfigure del compositor
    // por frame). Lo que recibe input lo decide la máscara.
    anchors.left: true
    anchors.right: true
    // El principal deja lugar al launcher abierto desde el arranque: cambiar
    // el tamaño de la ventana al abrir sería un reconfigure del compositor.
    implicitHeight: Math.ceil(edgeGap + Math.max(barH + slack, main ? launcherPanel.maxHeight : 0) + Theme.shadowMargin)

    Surface {
        id: bar

        width: root.lerp(root.lerp(root.restW, root.openW, root.progress), root.launcherW, root.lProgress)
        height: root.px(root.lerp(root.barH, launcherPanel.implicitHeight, root.lProgress))
        x: root.px((root.width - width) / 2)
        y: root.px(root.fromEdge(root.edgeGap, height))
        // Pastilla: redonda. Launcher: el radio grande de los paneles.
        radius: root.lerp(height / 2, Theme.radius.xl, root.lFade)
        material: root.mix(root.mix(Theme.material.thin, Theme.material.regular, root.fadeProgress), Theme.material.thick, root.lFade)
    }

    // El launcher, centrado en el vidrio y recortado a él: el vidrio lo
    // descubre al crecer.
    Item {
        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true
        visible: root.main

        LauncherPanel {
            id: launcherPanel

            x: Math.round((parent.width - width) / 2)
            y: 0
            width: root.launcherW
            fieldHeight: root.barH
            radius: Theme.radius.xl
            opacity: root.lFade * root.lFade
            enabled: root.launcherOn
        }
    }

    // Los controles quedan quietos en su lugar final: el vidrio, al crecer,
    // los descubre.
    Item {
        id: uncover

        x: bar.x
        y: bar.y
        width: bar.width
        height: bar.height
        clip: true
        opacity: root.contentFade
        enabled: root.revealed
        visible: root.main

        // Cada grupo va en una caja de sideW pegada a su punta de la barra:
        // el de la izquierda alineado a la derecha, el otro a la izquierda.
        IconButton {
            id: left

            icon: "apps"
            checked: root.fake.backgroundApps
            onClicked: root.fake.backgroundApps = !root.fake.backgroundApps
            x: Math.round(root.restX - root.ext + root.pad + sideW.value - width) - uncover.x
            y: Math.round((uncover.height - height) / 2)
        }
        RightControls {
            id: right

            fake: root.fake
            x: Math.round(root.restX + root.restW + root.ext - root.pad - sideW.value) - uncover.x
            y: Math.round((uncover.height - height) / 2)
        }
    }

    Workspaces {
        id: workspaces

        ids: root.ws.ids
        current: root.ws.active
        onPicked: id => Services.Workspaces.goTo(id)
        opacity: 1 - root.lFade
        enabled: !root.launcherOn
        x: root.px(root.restX + root.restPad)
        y: root.px(bar.y + (bar.height - height) / 2)
        width: implicitWidth
        height: implicitHeight
    }

    Clock {
        id: clock

        fake: root.fake
        visible: root.main
        opacity: 1 - root.lFade
        width: implicitWidth
        height: implicitHeight
        x: root.px(workspaces.x + workspaces.width + root.wsGap)
        y: root.px(bar.y + (bar.height - height) / 2)
    }
}
