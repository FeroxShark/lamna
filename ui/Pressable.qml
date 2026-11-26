import QtQuick
import qs.debug
import qs.motion
import qs.theme

// Todo lo que se toca (SMOOTHNESS §4): hover, press, foco de teclado y la
// acción en el release.
//
//     Pressable {
//         onClicked: popup.toggle()
//         Text { anchors.centerIn: parent; text: "Abrir" }
//     }
//
// El hover y el press arrancan en el frame siguiente al input. El press
// achica solo lo que se ve: la zona de click queda quieta y nunca mide menos
// de Theme.hitTarget, aunque el item sea más chico.
Item {
    id: root

    property real radius: Theme.radius.sm
    property real padding: Theme.space.sm
    // Resorte del hover y del press, y el de soltar.
    property SpringToken token: Motion.snappy
    property SpringToken exitToken: Motion.snappyExit

    readonly property bool hovered: area.containsMouse
    // Con el mouse adentro y el botón apretado, o con Espacio/Enter apretado.
    readonly property bool pressed: area.containsPress || _keyDown

    default property alias content: holder.data

    // Se dispara al soltar adentro, o al soltar Espacio/Enter con el foco.
    signal clicked()
    // Click derecho (solo si `acceptedButtons` lo incluye): el menú de algo.
    signal secondaryClicked()
    property int acceptedButtons: Qt.LeftButton
    // Zona de click: por defecto nunca menos de Theme.hitTarget. Una fila de
    // botones pegados que no llegan a eso (los íconos de las ventanas en
    // Workspaces) la achica al paso entre ellos, para no pisarse.
    property real hitWidth: Math.max(width, Theme.hitTarget)
    property real hitHeight: Math.max(height, Theme.hitTarget)

    property bool _keyDown: false

    // Mide lo que hace el dueño en onClicked (Debug.active).
    function _emitClicked() {
        if (!Debug.active) {
            clicked();
            return;
        }
        const t0 = Debug.mark();
        clicked();
        Debug.elapsed("Pressable.clicked", t0, _label); // i18n: no
    }

    // Para el log: el objectName, o el texto del primer hijo que tenga.
    function _label(): string {
        if (objectName)
            return objectName;
        const pending = [holder];
        while (pending.length > 0) {
            const item = pending.shift();
            if (item !== holder && typeof item.text === "string" && item.text !== "")
                return `"${item.text}"`;
            for (const child of item.children)
                pending.push(child);
        }
        return "unnamed"; // i18n: no
    }

    function _isActionKey(key: int): bool {
        return key === Qt.Key_Space || key === Qt.Key_Return || key === Qt.Key_Enter;
    }

    implicitWidth: Math.max(Theme.hitTarget, holder.childrenRect.width + padding * 2)
    implicitHeight: Math.max(Theme.hitTarget, holder.childrenRect.height + padding * 2)
    activeFocusOnTab: true

    Keys.onPressed: event => {
        if (!_isActionKey(event.key))
            return;
        if (!event.isAutoRepeat)
            _keyDown = true;
        event.accepted = true;
    }
    Keys.onReleased: event => {
        if (!_keyDown || event.isAutoRepeat || !_isActionKey(event.key))
            return;
        _keyDown = false;
        event.accepted = true;
        _emitClicked();
    }
    onActiveFocusChanged: {
        if (!activeFocus)
            _keyDown = false;
    }

    Spring {
        id: hover
        objectName: "Pressable.hover"
        token: root.hovered ? root.token : Motion.hoverLeave
        to: root.hovered ? 1 : 0
        fade: true
    }
    Spring {
        id: press
        objectName: "Pressable.press"
        token: root.pressed ? root.token : root.exitToken
        to: root.pressed ? 1 : 0
        fade: true
    }
    Spring {
        id: focusRing
        token: root.token
        to: root.activeFocus ? 1 : 0
        fade: true
    }

    MouseArea {
        id: area

        anchors.centerIn: parent
        width: root.hitWidth
        height: root.hitHeight
        hoverEnabled: true
        acceptedButtons: root.acceptedButtons
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton)
                root.secondaryClicked();
            else
                root._emitClicked();
        }
    }

    Item {
        anchors.fill: parent
        scale: Motion.pressAt(press.value)

        Item {
            id: holder

            anchors.fill: parent
        }

        // Las capas de feedback van encima del contenido: si el contenido
        // tiene fondo propio (un chip, uno elegido con el acento), debajo
        // quedarían tapadas.
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: Theme.hoverTint
            opacity: hover.value
        }
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: Theme.pressTint
            opacity: press.value
        }

        // Foco de teclado: el mismo anillo en todo el shell.
        Rectangle {
            anchors.fill: parent
            radius: root.radius
            color: "transparent"
            border.width: Theme.focusWidth
            border.color: Theme.accent
            opacity: focusRing.value
        }
    }
}
