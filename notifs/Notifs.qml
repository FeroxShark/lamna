pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.debug
import qs.i18n
import qs.motion
import qs.services as Services

// Servidor de notificaciones del shell (org.freedesktop.Notifications). La
// vista es NotifsWindow (una capa arriba a la derecha del monitor principal,
// mapeada desde el arranque); el panel, NotifPanel (nace de la campanita de
// la pastilla); el IPC, NotifsIpc.
//
//     Notifs.dismiss(key)        la descarta: leída y cerrada (click en la tarjeta)
//     Notifs.remove(key)         la saca del historial (y la cierra)
//     Notifs.invoke(key, id)     corre una acción (un botón)
//     Notifs.expire(key)         a la tarjeta se le acabó el tiempo
//     Notifs.setDnd(true)        no molestar: no sale nada salvo las críticas
//     Notifs.quiet               no molestar manual (`dnd`) o automático (`autoReason`)
//     Notifs.markRead()          todo el historial leído (apaga la campanita)
//     Notifs.dismissUnread()     descarta las no leídas ("borrar todo" del panel)
//     Notifs.clearHistory()      vacía el historial
//     Notifs.showPanel(monitor)  abre el panel en la pastilla de ese monitor
//     Notifs.toggleStack(app)    despliega o repliega la pila de una app (tarjetas)
//     Notifs.startReply(key)     abre el campo de respuesta de una tarjeta
//     Notifs.reply(key, texto)   manda la respuesta inline y la descarta
//
// Lo que se ve son las tarjetas de `popups` (ListModel: la vista la recorre
// con un Repeater y agregar una no recrea las otras). Cada una guarda una
// copia de lo que muestra, así la salida se dibuja igual aunque el objeto
// Notification ya no exista. Si la app reemplaza una notificación
// (replaces_id), Quickshell actualiza el mismo objeto sin avisar de nuevo:
// se escuchan sus cambios, la tarjeta se actualiza y vuelve a contar (si ya
// no estaba a la vista, vuelve a salir).
//
// El historial (`history`, otro ListModel) son copias planas, de la más
// nueva a la más vieja, hasta `historyLimit`. Sobrevive a un reinicio del
// shell: se guarda en ~/.local/state/shell/notifs-historial.json (ver
// "Persistencia" abajo). Que la tarjeta se vaya sola no
// cierra la notificación: el objeto sigue vivo (`live`) y sus botones andan
// desde el panel hasta que se descarte, la cierre la app o se caiga del
// historial. Una notificación queda sin leer si expiró sola o llegó con no
// molestar; la que se clickeó, se respondió con un botón, se descartó o la
// cerró la app, queda leída. Abrir el panel no marca nada; pedir el
// historial por IPC lo marca leído.
//
// Las tarjetas de una misma app se apilan (la vista, NotifsWindow): la más
// nueva adelante y detrás asoman las otras, con un "+N". `groupKey` dice a
// qué pila va una (las críticas nunca se apilan); `expandedApps` son las
// pilas desplegadas. Con más de `maxStack` en una pila, la más vieja expira;
// con más de `maxPopups` pilas, expira la que tiene la más nueva más vieja.
//
// Responder desde la tarjeta: si la app ofrece `inline-reply` (el
// NotificationServer lo anuncia con inlineReplySupported y la notificación
// trae hasInlineReply), la tarjeta muestra "Responder". `replyKey` es la
// tarjeta que se está escribiendo (0 = ninguna): la ventana pide el teclado
// a demanda y esa tarjeta no expira.
//
// Lo que sale del historial (`remove`, `clearHistory`) queda marcado `gone`
// mientras el panel lo anima saliendo, y el panel lo saca (`_purge`); sin
// panel (`views` en 0) sale de una.
Singleton {
    id: root

    // Pilas (apps) a la vista a la vez: con una más, se va la más vieja.
    readonly property int maxPopups: 4
    // Tarjetas en una misma pila: con una más, la más vieja de la pila se va.
    readonly property int maxStack: 5
    readonly property int historyLimit: 50

    property bool dnd: false
    // No molestar automático (Ferox 2026-11-19): por qué rige ahora ("" =
    // no rige). Lo escribe shell.qml desde Gamer, Clients y Grabacion: modo
    // gamer ("gamer"), una ventana en pantalla completa en el monitor de las
    // notificaciones ("pantalla completa") o grabando ("grabando"). Se
    // apaga solo al terminar; el manual (`dnd`) no lo toca.
    property string autoReason: ""
    // No sale ninguna tarjeta (salvo las críticas): manual o automático. La
    // pastilla lo muestra (la campanita tachada, MaquetaA).
    readonly property bool quiet: dnd || autoReason !== ""
    onQuietChanged: {
        if (quiet)
            _hideLoud();
    }
    // Con esto en true suena un sonido del sistema al salir una tarjeta
    // (Ajustes.notifSound, apagado de entrada; el sonido es de
    // /usr/share/sounds/freedesktop, no uno sintetizado).
    readonly property bool soundOn: Services.Settings.notifSound
    property int sounds: 0
    // Solo para probar el deslizar sin mouse (NotifsIpc `deslizarPrueba`): px.
    property real swipePreview: -1

    // { key, appName, summary, body, image, icon, system, urgency, actions
    //   (JSON), hasDefault, canReply, replyHint, timeout (ms, -1 = holdMs),
    //   serial, leaving }
    readonly property ListModel popups: ListModel {}
    // { key, nid, time, appName, summary, body, icon, system, urgency,
    //   actions (JSON), hasDefault, read, live, gone }
    readonly property ListModel history: ListModel {}
    property int unread: 0
    // Las sin leer por app, de la que tiene la más nueva a la más vieja:
    // [{ app, icon, system, count }] (la pantalla de bloqueo: ícono y cuántas,
    // nunca el contenido).
    property var unreadApps: []
    // En el historial, sin contar lo que está saliendo.
    property int kept: 0

    // El panel (NotifPanel): abierto o no, y en qué monitor.
    property bool panelOpen: false
    property string panelScreen: ""
    // Paneles instanciados (uno por pastilla): los que animan la salida del
    // historial.
    property int views: 0

    // Pilas desplegadas: grupo (groupKey) → true.
    property var expandedApps: ({})
    // Lo mismo en el panel (NotifPanel): app → true. Se vacía al cerrarlo.
    property var panelStacks: ({})
    // La tarjeta que se está respondiendo (0 = ninguna) y, para probar sin
    // la app, lo último que se "mandó" a una simulada.
    property int replyKey: 0
    property string lastReply: ""

    // Para `status`.
    property int received: 0
    property int shown: 0
    property int suppressed: 0

    // key → Notification vivo (mientras no se cierre).
    property var _objects: ({})
    property int _nextKey: 1
    // Nombre de ícono → ruta (Quickshell.iconPath recorre el tema en disco).
    property var _icons: ({})

    function showPanel(screen: string) {
        panelScreen = screen;
        panelOpen = true;
    }
    function hidePanel() {
        panelOpen = false;
    }
    function togglePanel(screen: string) {
        if (panelOpen && panelScreen === screen)
            hidePanel();
        else
            showPanel(screen);
    }

    // A qué pila va una tarjeta: su app; una crítica va sola.
    function groupKey(appName: string, urgency: int, key: int): string {
        return urgency === 2 ? `!${key}` : appName;
    }
    function isExpanded(group: string): bool {
        return expandedApps[group] === true;
    }
    function toggleStack(group: string) {
        const next = Object.assign({}, expandedApps);
        if (next[group])
            delete next[group];
        else
            next[group] = true;
        expandedApps = next;
    }

    function togglePanelStack(group: string) {
        const next = Object.assign({}, panelStacks);
        if (next[group])
            delete next[group];
        else
            next[group] = true;
        panelStacks = next;
    }

    function startReply(key: int) {
        replyKey = key;
    }
    function stopReply() {
        replyKey = 0;
    }
    // Manda la respuesta (la app la recibe por inline-reply) y descarta la
    // tarjeta, como un botón de acción. Una simulada no tiene app: queda en
    // `lastReply`.
    function replyToCurrent(text: string) {
        reply(replyKey, text);
    }
    function reply(key: int, text: string) {
        const t = text.trim();
        if (t === "")
            return;
        replyKey = 0;
        _markRead(key);
        const n = _objects[key];
        if (n && n.hasInlineReply) {
            const resident = n.resident;
            n.sendInlineReply(t);
            if (!resident && _objects[key])
                _objects[key].dismiss();
            else
                _leave(key);
        } else {
            lastReply = `${key}: ${t}`;
            _leave(key);
        }
    }

    function setDnd(on: bool) {
        dnd = on;
        if (on)
            _hideLoud();
    }
    // Lo que estaba a la vista se va como si hubiera expirado (queda sin
    // leer en el historial), menos las críticas.
    function _hideLoud() {
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            if (!p.leaving && p.urgency !== 2)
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
    function dismissUnread() {
        for (const key of _keys(e => !e.read && !e.gone))
            dismiss(key);
    }
    function remove(key: int) {
        const i = _entryIndex(key);
        if (i < 0)
            return;
        history.setProperty(i, "gone", true);
        dismiss(key);
        _recount();
        if (views === 0)
            _purge(key);
    }
    function clearHistory() {
        for (const key of _keys(e => !e.gone))
            remove(key);
    }
    // La tarjeta se va; la notificación sigue viva (y sin leer).
    function expire(key: int) {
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
        for (let i = 0; i < history.count; i++) {
            if (!history.get(i).read)
                history.setProperty(i, "read", true);
        }
        _recount();
    }

    // La vista avisa que la tarjeta terminó de salir.
    function _drop(key: int) {
        const i = _indexOf(key);
        if (i >= 0)
            popups.remove(i);
    }
    // El panel avisa que la entrada terminó de salir del historial.
    function _purge(key: int) {
        const i = _entryIndex(key);
        if (i >= 0 && history.get(i).gone) {
            history.remove(i);
            _scheduleSave();
        }
    }

    // Edad de una entrada para el panel: "ahora", "hace 5 min", "hace 2 h" o
    // la fecha.
    function ageText(time: real, now: real): string {
        const minutes = Math.floor(Math.max(0, now - time) / 60000);
        if (minutes < 1)
            return I18n.tr("now");
        if (minutes < 60)
            return I18n.tr("{n} min ago", { n: minutes });
        const hours = Math.floor(minutes / 60);
        if (hours < 24)
            return I18n.tr("{n} h ago", { n: hours });
        return Qt.formatDateTime(new Date(time), "dd/MM HH:mm");
    }

    // --- Persistencia ---------------------------------------------------------

    // Archivo del historial: run.sh lo define (SHELL_NOTIFS_HISTORY); la
    // instancia de prueba lo apunta a /tmp.
    readonly property string _historyEnv: Quickshell.env("SHELL_NOTIFS_HISTORY") || Quickshell.env("SHELL_NOTIFS_HISTORIAL") // lang-check: no
    readonly property string _stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/shell"
    readonly property string historyPath: _historyEnv || (_stateDir + "/notifs-history.json")
    readonly property string _legacyHistoryPath: _stateDir + "/notifs-historial.json" // lang-check: no
    property bool _legacyHistoryTried: false
    // Hasta que el archivo se leyó, no se escribe: si no, un historial a
    // medias pisaría lo guardado.
    property bool _historyLoaded: false

    Process {
        command: ["mkdir", "-p", root.historyPath.slice(0, root.historyPath.lastIndexOf("/")) || "/"]
        running: true
    }
    FileView {
        id: historyFile

        path: root.historyPath
        // Escribe a un temporal y lo renombra: un corte a mitad de escritura
        // no deja el archivo a medias.
        atomicWrites: true
        printErrors: false
        onLoaded: root._restoreHistory(text())
        onLoadFailed: error => {
            // Ausente: historial vacío, sin ruido. Otro error (permisos, E/S):
            // no se escribe encima de un archivo que no se pudo leer.
            if (error === FileViewError.FileNotFound) {
                if (root._historyEnv === "" && !root._legacyHistoryTried) {
                    root._legacyHistoryTried = true;
                    legacyHistoryFile.path = root._legacyHistoryPath;
                } else {
                    root._historyLoaded = true;
                }
            } else {
                console.warn("Notifs: could not read history:", FileViewError.toString(error));
            }
        }
        onSaveFailed: error => console.warn("Notifs: could not save history:", FileViewError.toString(error)) // i18n: no
    }
    FileView {
        id: legacyHistoryFile

        path: ""
        printErrors: false
        onLoaded: {
            if (path === "")
                return;
            root._restoreHistory(text());
            root._scheduleSave();
        }
        onLoadFailed: error => {
            if (path === "")
                return;
            root._historyLoaded = true;
            if (error !== FileViewError.FileNotFound)
                console.warn("Notifs: could not read legacy history:", FileViewError.toString(error)); // i18n: no
        }
    }
    // Agrupa los cambios: se escribe 1 s después del último.
    Timer {
        id: historySaveTimer

        interval: 1000
        onTriggered: root._saveHistory()
    }
    function _scheduleSave() {
        if (_historyLoaded)
            historySaveTimer.restart();
    }
    // Las entradas que se están yendo (gone) no se guardan.
    function _saveHistory() {
        const out = [];
        for (let i = 0; i < history.count; i++) {
            const e = history.get(i);
            if (e.gone)
                continue;
            out.push({ appName: e.appName, summary: e.summary, body: e.body, icon: e.icon, image: e.image, system: e.system, urgency: e.urgency, time: e.time, read: e.read });
        }
        historyFile.setText(JSON.stringify(out, null, 2) + "\n");
    }
    // Carga lo guardado como copias sin objeto (live: false, sin acciones).
    // Va al final de `history`: lo que llegó antes de leer el archivo es más
    // nuevo. Archivo corrupto o con otra forma = historial vacío, sin aviso.
    function _restoreHistory(text: string) {
        _historyLoaded = true;
        let saved = [];
        try {
            const parsed = JSON.parse(text);
            if (Array.isArray(parsed))
                saved = parsed;
        } catch (err) {
            saved = [];
        }
        const urgencies = [0, 1, 2];
        let room = historyLimit - history.count;
        for (let i = 0; i < saved.length && room > 0; i++) {
            const e = saved[i];
            if (!e || typeof e !== "object" || typeof e.time !== "number")
                continue;
            history.append({
                key: _nextKey++,
                nid: 0,
                time: e.time,
                read: e.read === true,
                live: false,
                gone: false,
                appName: String(e.appName ?? ""),
                summary: String(e.summary ?? ""),
                body: String(e.body ?? ""),
                icon: String(e.icon ?? ""),
                image: typeof e.image === "string" && e.image.startsWith("file://") ? e.image : "",
                system: e.system === true,
                urgency: urgencies.indexOf(e.urgency) >= 0 ? e.urgency : 1,
                actions: "[]",
                hasDefault: false
            });
            room -= 1;
        }
        _recount();
    }

    // --- Llegada --------------------------------------------------------------

    function _received(n: Notification) {
        received += 1;
        const key = _nextKey++;
        const data = _snapshot(n);
        n.tracked = true;
        _objects[key] = n;
        n.closed.connect(reason => root._closed(key, reason));
        const refresh = () => root._refresh(key);
        n.summaryChanged.connect(refresh);
        n.bodyChanged.connect(refresh);
        n.imageChanged.connect(refresh);
        n.appIconChanged.connect(refresh);
        n.actionsChanged.connect(refresh);
        n.hasInlineReplyChanged.connect(refresh);
        n.inlineReplyPlaceholderChanged.connect(refresh);
        n.urgencyChanged.connect(refresh);
        n.expireTimeoutChanged.connect(refresh);

        history.insert(0, Object.assign({ key: key, nid: n.id, time: Date.now(), read: false, live: true, gone: false }, _plain(data)));
        _trim();
        _recount();
        // Con no molestar (manual o automático) solo pasan las críticas.
        if (quiet && data.urgency !== 2) {
            suppressed += 1;
            return;
        }
        _pop(key, data);
    }

    // Una de mentira, sin objeto ni acciones (para probar sin el bus:
    // `notifs simular`). Entra como cualquier otra; el ícono, el de la app
    // por su nombre, si lo hay ("Firefox", "Telegram").
    function simulate(appName: string, summary: string, body: string, critical: bool, canReply = false) {
        received += 1;
        const key = _nextKey++;
        const data = { appName: _appLabel(appName, _isSystem(appName, "")), summary: summary, body: body, image: "", icon: _appIcon("", "", appName), system: _isSystem(appName, ""), urgency: critical ? 2 : 1, actions: "[]", hasDefault: false, canReply: canReply, replyHint: canReply ? I18n.tr("Write your reply") : "", timeout: -1 };
        history.insert(0, Object.assign({ key: key, nid: 0, time: Date.now(), read: false, live: false, gone: false }, _plain(data)));
        _trim();
        _recount();
        if (quiet && !critical) {
            suppressed += 1;
            return;
        }
        _pop(key, data);
    }

    function _pop(key: int, data: var) {
        const group = groupKey(data.appName, data.urgency, key);
        // Una pila que no llegó a tener dos arranca cerrada.
        if (_liveIn(group) < 2 && expandedApps[group])
            toggleStack(group);
        popups.insert(0, Object.assign({ key: key, serial: 0, leaving: false }, data));
        shown += 1;
        _chime(data.urgency);
        // Lo que ya no entra se va: la más vieja de una pila llena y, con
        // más pilas que lugares, la pila entera de la más vieja.
        const groups = [];
        const byGroup = {};
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            if (p.leaving)
                continue;
            const g = groupKey(p.appName, p.urgency, p.key);
            if (!byGroup[g]) {
                byGroup[g] = [];
                groups.push(byGroup[g]);
            }
            byGroup[g].push(p.key);
        }
        for (const keys of groups) {
            while (keys.length > maxStack)
                expire(keys.pop());
        }
        while (groups.length > maxPopups) {
            for (const k of groups.pop())
                expire(k);
        }
    }
    // Cuántas tarjetas a la vista (sin las que se están yendo) tiene una pila.
    function _liveIn(group: string): int {
        let n = 0;
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            if (!p.leaving && groupKey(p.appName, p.urgency, p.key) === group)
                n += 1;
        }
        return n;
    }

    // Lo que se cae del historial se cierra de verdad.
    function _trim() {
        while (history.count > historyLimit) {
            const key = history.get(history.count - 1).key;
            history.remove(history.count - 1);
            const n = _objects[key];
            if (n)
                n.expire();
        }
    }

    function _snapshot(n: Notification): var {
        const critical = n.urgency === NotificationUrgency.Critical;
        const acts = _actionsOf(n);
        const system = _isSystem(n.appName || "", n.desktopEntry || "");
        return {
            appName: _appLabel(n.appName || "", system),
            summary: n.summary || "",
            body: n.body || "",
            image: _imageOf(n),
            icon: _iconOfImage(n) || _iconOf(n),
            system: system,
            urgency: critical ? 2 : n.urgency === NotificationUrgency.Low ? 0 : 1,
            // "default" es el click en la tarjeta, no un botón.
            actions: JSON.stringify(acts.filter(a => a.identifier !== "default").map(a => ({ id: a.identifier, text: a.text }))),
            hasDefault: acts.some(a => a.identifier === "default"),
            canReply: n.hasInlineReply,
            replyHint: n.inlineReplyPlaceholder || "",
            // expireTimeout viene en ms (medido: notify-send -t 2000 da 2000);
            // -1 o 0 = lo que diga el servidor (holdMs), también las críticas.
            timeout: n.expireTimeout > 0 ? Math.round(n.expireTimeout) : -1
        };
    }
    // Lo que va al historial: la miniatura solo si es un archivo (una
    // captura), y el cuerpo sin marcado. Las
    // acciones valen mientras el objeto viva (`live`).
    function _plain(data: var): var {
        return { appName: data.appName, summary: data.summary, body: _stripMarkup(data.body), icon: data.icon, image: data.image.startsWith("file://") ? data.image : "", system: data.system, urgency: data.urgency, actions: data.actions, hasDefault: data.hasDefault };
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

    // La imagen de la notificación: la foto del que escribe, la miniatura de
    // una captura (image-data o image-path con una ruta). Un `-i nombre` de
    // notify-send llega como image-path y Quickshell lo pasa a
    // image://icon/nombre aunque el tema no lo tenga: eso no es una imagen
    // sino un ícono (`_iconOfImage`), así que acá da "".
    function _imageOf(n: Notification): string {
        const image = n.image || "";
        if (image.startsWith("image://icon/")) {
            const name = image.slice(13);
            return name.startsWith("/") ? "file://" + name : "";
        }
        return image.startsWith("/") ? "file://" + image : image;
    }
    // El ícono que pidió la notificación con `-i nombre`: el más específico,
    // antes que el de la app. "" si no vino uno, si el tema no lo tiene o si
    // es una ruta (eso es una imagen: la miniatura de una captura).
    function _iconOfImage(n: Notification): string {
        const image = n.image || "";
        if (!image.startsWith("image://icon/"))
            return "";
        const name = image.slice(13);
        return name.startsWith("/") ? "" : _resolve(name);
    }

    // El ícono de la app: app_icon (nombre del tema, ruta o URL), el de su
    // .desktop (el hint desktop-entry, o el que DesktopEntries le adivina al
    // nombre de la app), el del tema con el nombre de la app normalizado
    // (_nameVariants) y por último el de iconAliases. "" si nada se
    // encuentra (la vista dibuja la baldosa con la inicial).
    function _iconOf(n: Notification): string {
        return _appIcon(n.appIcon || "", n.desktopEntry || "", n.appName || "");
    }
    function _appIcon(appIcon: string, desktopEntry: string, appName: string): string {
        const tries = [appIcon];
        for (const id of [desktopEntry, appName]) {
            const entry = id !== "" ? DesktopEntries.heuristicLookup(id) : null;
            if (entry)
                tries.push(entry.icon);
        }
        tries.push(desktopEntry);
        const variants = _nameVariants(appName);
        for (const v of variants)
            tries.push(v);
        for (const v of variants)
            for (const alias of iconAliases[v] ?? [])
                tries.push(alias);
        for (const name of tries) {
            const path = _resolve(name || "");
            if (path !== "")
                return path;
        }
        return "";
    }
    // El nombre de la app como nombre de ícono: en minúsculas, con guiones
    // en vez de espacios, junto y la primera palabra ("CachyOS Update" →
    // cachyos update, cachyos-update, cachyosupdate, cachyos).
    function _nameVariants(appName: string): var {
        const lower = appName.trim().toLowerCase();
        if (lower === "")
            return [];
        const words = lower.split(/[\s_]+/);
        const out = [];
        for (const v of [lower, words.join("-"), words.join(""), words[0]])
            if (out.indexOf(v) < 0)
                out.push(v);
        return out;
    }
    // Apps que no mandan un ícono que el tema tenga, por nombre normalizado:
    // nombres del tema o rutas, en orden. El aviso de reinicio de CachyOS
    // (cachyos-hooks) llega como "CachyOS Update" con system-reboot, que
    // Adwaita no tiene.
    readonly property var iconAliases: ({
            "cachyos": ["distributor-logo-cachyos", "/usr/share/icons/cachyos.svg", "cachyos-pi"],
            "arch": ["distributor-logo-archlinux", "archlinux-logo"],
            "archlinux": ["distributor-logo-archlinux", "archlinux-logo"]
        })
    // Del sistema: sin app (notify-send pelado), uwsm, systemd o el propio
    // shell. Van con el logo del sistema en vez del ícono que manden (uwsm
    // manda applications-system).
    readonly property var systemApps: ["", "notify-send", "uwsm", "systemd", "shell", "quickshell", "sistema", "grabacion", "captura", "colorpicker"]
    function _isSystem(appName: string, desktopEntry: string): bool {
        return desktopEntry === "" && systemApps.indexOf(appName.trim().toLowerCase()) >= 0;
    }
    // El símbolo (Material Symbols) de la baldosa de una app del sistema:
    // cada pieza del shell con el suyo; el genérico, la campana, es el último
    // recurso (era un chip: "memory", que no decía nada).
    readonly property var systemSymbols: ({
            "captura": "photo_camera",
            "grabacion": "videocam",
            "colorpicker": "colorize",
            "uwsm": "terminal",
            "systemd": "settings"
        })
    function symbolFor(appName: string): string {
        return systemSymbols[appName.trim().toLowerCase()] ?? "notifications";
    }
    // Lo que se lee como app: "Sistema" si no dijo quién es (notify-send
    // pelado da "notify-send").
    function _appLabel(appName: string, system: bool): string {
        const name = appName.trim();
        return system && (name === "" || name === "notify-send") ? I18n.tr("System") : name;
    }
    // Cuánto queda a la vista una tarjeta (Ferox 2026-11-19: "a veces mucho,
    // a veces poco"). 0 = hasta que se descarte:
    //   - una crítica no se va sola;
    //   - si la app pide un tiempo (`expire_timeout`), ese;
    //   - si no, el mínimo de la Configuración (Ajustes.notifSeconds, 4 s de
    //     entrada) y, por cada palabra más allá de las que entran en ese
    //     mínimo (Motion.notifFreeWords), Motion.notifPerWordMs más, hasta
    //     Motion.notifMaxMs (o el mínimo, si es mayor); con botones de
    //     acción, Motion.notifActionsMs más; el tiempo que pide una app, a lo
    //     sumo Motion.notifAppMaxMs.
    function holdMs(timeout: int, urgency: int, summary: string, body: string, hasActions: bool): int {
        if (urgency === 2)
            return 0;
        const base = Services.Settings.notifSeconds * 1000;
        // Lo que pide la app, nunca menos que el mínimo de Configuración ni más
        // que el tope (Ferox 2026-11-19: apps que piden 2-3 s pasaban sin verse).
        if (timeout > 0)
            return Math.min(Math.max(timeout, base), Math.max(base, Motion.notifMaxMs));
        const words = _stripMarkup(`${summary} ${body}`).split(/\s+/).filter(w => w !== "").length;
        const extra = Math.max(0, words - Motion.notifFreeWords) * Motion.notifPerWordMs;
        return Math.min(base + extra, Math.max(base, Motion.notifMaxMs)) + (hasActions ? Motion.notifActionsMs : 0);
    }

    // El sonido (Configuración → Comportamiento → "Sonido al llegar", apagado
    // de entrada): uno de los del tema de sonidos de freedesktop que ya está
    // en el sistema, con pw-play. Solo suena una que sale a la vista: con no
    // molestar, no.
    readonly property string soundDir: "/usr/share/sounds/freedesktop/stereo/"
    function _chime(urgency: int) {
        if (!soundOn)
            return;
        sounds += 1;
        Quickshell.execDetached(["pw-play", soundDir + (urgency === 2 ? "dialog-warning.oga" : "message-new-instant.oga")]);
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
            _icons[name] = Debug.measure("notifs.icono", () => Quickshell.iconPath(name, true));
        return _icons[name];
    }

    // La app la reemplazó: al historial arriba y sin leer, y la tarjeta se
    // actualiza o vuelve a salir.
    function _refresh(key: int) {
        const n = _objects[key];
        if (!n)
            return;
        const data = _snapshot(n);
        const e = _entryIndex(key);
        if (e >= 0 && !history.get(e).gone) {
            history.set(e, Object.assign({ time: Date.now(), read: false }, _plain(data)));
            if (e > 0)
                history.move(e, 0, 1);
            _recount();
        }
        const i = _indexOf(key);
        if (i >= 0 && !popups.get(i).leaving) {
            popups.set(i, Object.assign({ key: key, serial: popups.get(i).serial + 1, leaving: false }, data));
            return;
        }
        if (quiet && data.urgency !== 2)
            return;
        // La que sale todavía está en el modelo: se va, y entra una nueva arriba.
        if (i >= 0)
            popups.setProperty(i, "key", -key);
        _pop(key, data);
    }

    function _closed(key: int, reason: int) {
        delete _objects[key];
        const e = _entryIndex(key);
        if (e >= 0) {
            history.setProperty(e, "live", false);
            history.setProperty(e, "actions", "[]");
            history.setProperty(e, "hasDefault", false);
        }
        // La cerró la app, o la descartó Ferox: vista.
        if (reason !== NotificationCloseReason.Expired)
            _markRead(key);
        _leave(key);
    }

    function _leave(key: int) {
        if (replyKey === key)
            replyKey = 0;
        const i = _indexOf(key);
        if (i >= 0)
            popups.setProperty(i, "leaving", true);
    }

    function _markRead(key: int) {
        const i = _entryIndex(key);
        if (i >= 0 && !history.get(i).read) {
            history.setProperty(i, "read", true);
            _recount();
        }
    }

    function _recount() {
        let u = 0, k = 0;
        const apps = [];
        for (let i = 0; i < history.count; i++) {
            const e = history.get(i);
            if (e.gone)
                continue;
            k += 1;
            if (!e.read) {
                u += 1;
                const a = apps.find(x => x.app === e.appName);
                if (a)
                    a.count += 1;
                else
                    apps.push({ app: e.appName, icon: e.icon, system: e.system, count: 1 });
            }
        }
        unread = u;
        kept = k;
        unreadApps = apps;
        _scheduleSave();
    }

    // Las keys del historial que cumplen `test` (copiadas: el que llama
    // puede tocar el modelo).
    function _keys(test: var): var {
        const out = [];
        for (let i = 0; i < history.count; i++) {
            const e = history.get(i);
            if (test(e))
                out.push(e.key);
        }
        return out;
    }

    function _entryIndex(key: int): int {
        for (let i = 0; i < history.count; i++) {
            if (history.get(i).key === key)
                return i;
        }
        return -1;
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
        const list = [];
        for (let i = 0; i < history.count; i++) {
            const e = history.get(i);
            if (!e.gone)
                list.push(e);
        }
        return list.map(e => {
            const mark = e.read ? " " : "•";
            const urgent = e.urgency === 2 ? " [critical]" : ""; // i18n: no
            const body = e.body ? ` — ${e.body.replace(/\s*\n\s*/g, " ")}` : "";
            return `${mark} ${_clock(e.time)} ${e.appName || "?"}${urgent}: ${e.summary}${body}`;
        }).join("\n") || "empty"; // i18n: no
    }
    function describe(): string {
        const live = [];
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            live.push(`${p.key}${p.leaving ? "(saliendo)" : ""}:${p.timeout}ms`);
        }
        return `dnd=${dnd} auto=${autoReason || "-"} sonidos=${sounds} aVista=${live.join(",") || "-"} historial=${kept} sinLeer=${unread} panel=${panelOpen ? panelScreen : "off"} pilas=${Object.keys(expandedApps).join(",") || "-"} pilasPanel=${Object.keys(panelStacks).join(",") || "-"} respondiendo=${replyKey || "-"} ultimaRespuesta=${lastReply || "-"} recibidas=${received} mostradas=${shown} silenciadas=${suppressed}`;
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
            inlineReplySupported: true

            onNotification: n => Debug.measure("notifs.llegada", () => root._received(n))
        }
    }

    // "Arrancar en No molestar" (Configuración, Ajustes.dndAtStart): una sola
    // vez, cuando se terminó de leer ajustes.json. Cambiarlo después no toca
    // el no molestar de ahora.
    property bool _dndStartApplied: false
    function _applyDndAtStart() {
        if (_dndStartApplied || !Services.Settings.ready)
            return;
        _dndStartApplied = true;
        if (Services.Settings.dndAtStart)
            setDnd(true);
    }
    property Connections _ajustes: Connections {
        target: Services.Settings

        function onReadyChanged() {
            root._applyDndAtStart();
        }
    }
    Component.onCompleted: _applyDndAtStart()
}
