pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import qs.debug

// Servidor de notificaciones del shell (org.freedesktop.Notifications). La
// vista es NotifsWindow (una capa arriba a la derecha del monitor principal,
// mapeada desde el arranque); el IPC, NotifsIpc.
//
//     Notifs.dismiss(key)        la descarta (click en la tarjeta)
//     Notifs.invoke(key, id)     corre una acción (un botón)
//     Notifs.expire(key)         se le acabó el tiempo
//     Notifs.setDnd(true)        no molestar: no sale nada, el historial guarda igual
//     Notifs.markRead()          todo el historial leído (apaga el punto de la pastilla)
//
// Lo que se ve son las tarjetas de `popups` (ListModel: la vista la recorre
// con un Repeater y agregar una no recrea las otras). Cada una guarda una
// copia de lo que muestra, así la salida se dibuja igual aunque el objeto
// Notification ya no exista. Si la app reemplaza una notificación abierta
// (replaces_id), Quickshell actualiza el mismo objeto sin avisar de nuevo:
// se escuchan sus cambios y la tarjeta se actualiza y vuelve a contar.
//
// El historial (`history`) son copias planas, de la más nueva a la más
// vieja, hasta `historyLimit`. Una notificación queda sin leer si expiró
// sola o llegó con no molestar; la que se clickeó, se respondió con un botón
// o la cerró la app, queda leída. Pedir el historial por IPC lo marca leído.
Singleton {
    id: root

    // Tarjetas a la vista a la vez: con una más, la más vieja expira.
    readonly property int maxPopups: 4
    readonly property int historyLimit: 50

    property bool dnd: false

    // { key, appName, summary, body, image, icon, urgency, actions (JSON),
    //   timeout (ms, 0 = no expira), serial, leaving }
    readonly property ListModel popups: ListModel {}
    // { key, id, time, appName, summary, body, urgency, read }
    property var history: []
    readonly property int unread: history.reduce((n, e) => n + (e.read ? 0 : 1), 0)

    // Para `status`.
    property int received: 0
    property int shown: 0
    property int suppressed: 0

    // key → Notification vivo (mientras la app no la cierre).
    property var _objects: ({})
    property int _nextKey: 1
    // Nombre de ícono → ruta (Quickshell.iconPath recorre el tema en disco).
    property var _icons: ({})

    function setDnd(on: bool) {
        dnd = on;
        if (!on)
            return;
        // Lo que estaba a la vista se va como si hubiera expirado: queda
        // sin leer en el historial.
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            if (!p.leaving)
                expire(p.key);
        }
    }

    function dismiss(key: int) {
        _markRead(key);
        const n = _objects[key];
        if (n)
            n.dismiss();
        else
            _leave(key);
    }
    function dismissAll() {
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            if (!p.leaving)
                dismiss(p.key);
        }
    }
    function expire(key: int) {
        const n = _objects[key];
        if (n)
            n.expire();
        else
            _leave(key);
    }
    function invoke(key: int, identifier: string) {
        _markRead(key);
        const n = _objects[key];
        const action = n ? _actionsOf(n).find(a => a.identifier === identifier) : null;
        if (!action) {
            _leave(key);
            return;
        }
        const resident = n.resident;
        action.invoke();
        // Una no residente se descarta sola al invocar; por las dudas.
        if (!resident && _objects[key])
            _objects[key].dismiss();
    }

    function markRead() {
        if (unread === 0)
            return;
        history = history.map(e => e.read ? e : Object.assign({}, e, { read: true }));
    }
    function clearHistory() {
        history = [];
    }

    // La vista avisa que la tarjeta terminó de salir.
    function _drop(key: int) {
        const i = _indexOf(key);
        if (i >= 0)
            popups.remove(i);
    }

    // --- Llegada --------------------------------------------------------------

    function _received(n: Notification) {
        received += 1;
        const key = _nextKey++;
        const data = _snapshot(n);
        history = [Object.assign({ key: key, id: n.id, time: Date.now(), read: false }, _plain(data))].concat(history).slice(0, historyLimit);
        if (dnd) {
            suppressed += 1;
            return;
        }
        n.tracked = true;
        _objects[key] = n;
        n.closed.connect(reason => root._closed(key, reason));
        const refresh = () => root._refresh(key);
        n.summaryChanged.connect(refresh);
        n.bodyChanged.connect(refresh);
        n.imageChanged.connect(refresh);
        n.appIconChanged.connect(refresh);
        n.actionsChanged.connect(refresh);
        n.urgencyChanged.connect(refresh);
        n.expireTimeoutChanged.connect(refresh);

        popups.insert(0, Object.assign({ key: key, serial: 0, leaving: false }, data));
        shown += 1;
        // La más vieja a la vista expira si ya no entra.
        let live = 0;
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            if (p.leaving)
                continue;
            live += 1;
            if (live > maxPopups)
                expire(p.key);
        }
    }

    function _snapshot(n: Notification): var {
        const critical = n.urgency === NotificationUrgency.Critical;
        const acts = _actionsOf(n);
        return {
            appName: n.appName || "",
            summary: n.summary || "",
            body: n.body || "",
            image: _imageOf(n),
            icon: _iconOf(n),
            urgency: critical ? 2 : n.urgency === NotificationUrgency.Low ? 0 : 1,
            // "default" es el click en la tarjeta, no un botón.
            actions: JSON.stringify(acts.filter(a => a.identifier !== "default").map(a => ({ id: a.identifier, text: a.text }))),
            hasDefault: acts.some(a => a.identifier === "default"),
            // expireTimeout viene en ms (medido: notify-send -t 2000 da 2000);
            // -1 o 0 = lo que diga el servidor.
            timeout: critical ? 0 : n.expireTimeout > 0 ? Math.round(n.expireTimeout) : -1
        };
    }
    // Lo que va al historial: sin ícono, imagen ni acciones (el objeto ya
    // no va a existir) y el cuerpo sin marcado.
    function _plain(data: var): var {
        return { appName: data.appName, summary: data.summary, body: _stripMarkup(data.body), urgency: data.urgency };
    }
    function _stripMarkup(s: string): string {
        return s.replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&apos;/g, "'").replace(/&amp;/g, "&");
    }

    // Las acciones como arreglo de JS (n.actions es una lista de QML).
    function _actionsOf(n: Notification): var {
        const out = [];
        for (let i = 0; i < n.actions.length; i++)
            out.push(n.actions[i]);
        return out;
    }

    // La imagen de la notificación. Un `-i nombre` de notify-send llega
    // como image-path y Quickshell lo pasa a image://icon/nombre aunque el
    // tema no lo tenga: se resuelve como un ícono, "" si no está.
    function _imageOf(n: Notification): string {
        const image = n.image || "";
        return image.startsWith("image://icon/") ? _resolve(image.slice(13)) : image;
    }
    // El ícono de la app (app_icon, o el de su .desktop).
    function _iconOf(n: Notification): string {
        let name = n.appIcon || "";
        if (name === "" && n.desktopEntry) {
            const entry = DesktopEntries.heuristicLookup(n.desktopEntry);
            name = entry ? entry.icon : "";
        }
        return _resolve(name);
    }
    // Un nombre del tema, una ruta o una URL, a algo que Image pueda cargar.
    function _resolve(name: string): string {
        if (name === "")
            return "";
        if (name.startsWith("file://") || name.startsWith("image://"))
            return name;
        if (name.startsWith("/"))
            return "file://" + name;
        if (_icons[name] === undefined)
            _icons[name] = Debug.mide("notifs.icono", () => Quickshell.iconPath(name, true));
        return _icons[name];
    }

    function _refresh(key: int) {
        const n = _objects[key];
        const i = _indexOf(key);
        if (!n || i < 0)
            return;
        const data = _snapshot(n);
        const p = popups.get(i);
        popups.set(i, Object.assign({ key: key, serial: p.serial + 1, leaving: p.leaving }, data));
        history = history.map(e => e.key === key ? Object.assign({}, e, _plain(data), { read: false, time: Date.now() }) : e);
    }

    function _closed(key: int, reason: int) {
        delete _objects[key];
        // La cerró la app, o la descartó Ferox: vista.
        if (reason !== NotificationCloseReason.Expired)
            _markRead(key);
        _leave(key);
    }

    function _leave(key: int) {
        const i = _indexOf(key);
        if (i >= 0)
            popups.setProperty(i, "leaving", true);
    }

    function _markRead(key: int) {
        if (history.some(e => e.key === key && !e.read))
            history = history.map(e => e.key === key ? Object.assign({}, e, { read: true }) : e);
    }

    function _indexOf(key: int): int {
        for (let i = 0; i < popups.count; i++) {
            if (popups.get(i).key === key)
                return i;
        }
        return -1;
    }

    // --- IPC ------------------------------------------------------------------

    function _clock(ms: real): string {
        return Qt.formatDateTime(new Date(ms), "dd/MM HH:mm");
    }
    function historyText(): string {
        return history.map(e => {
            const mark = e.read ? " " : "•";
            const urgent = e.urgency === 2 ? " [crítica]" : "";
            const body = e.body ? ` — ${e.body.replace(/\s*\n\s*/g, " ")}` : "";
            return `${mark} ${_clock(e.time)} ${e.appName || "?"}${urgent}: ${e.summary}${body}`;
        }).join("\n") || "vacío";
    }
    function describe(): string {
        const live = [];
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            live.push(`${p.key}${p.leaving ? "(saliendo)" : ""}:${p.timeout}ms`);
        }
        return `dnd=${dnd} aVista=${live.join(",") || "-"} historial=${history.length} sinLeer=${unread} recibidas=${received} mostradas=${shown} silenciadas=${suppressed}`;
    }

    // SHELL_NOTIFS=0 (run.sh): sin servidor. Para una instancia de prueba
    // cuando el shell de Ferox ya tiene el nombre en el bus.
    readonly property bool enabled: Quickshell.env("SHELL_NOTIFS") !== "0"
    Variants {
        model: root.enabled ? [0] : []

        NotificationServer {
            required property int modelData

            keepOnReload: false
            persistenceSupported: true
            bodySupported: true
            bodyMarkupSupported: true
            bodyHyperlinksSupported: false
            bodyImagesSupported: false
            actionsSupported: true
            actionIconsSupported: false
            imageSupported: true
            inlineReplySupported: false

            onNotification: n => Debug.mide("notifs.llegada", () => root._received(n))
        }
    }
}
