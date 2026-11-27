pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import qs.debug
import qs.i18n
import qs.motion
import qs.services as Services

// The shell's notification server (org.freedesktop.Notifications). The view is
// NotifsWindow (a layer at the top of the main monitor, mapped from startup);
// the panel, NotifPanel (born from the pill's bell); the IPC, NotifsIpc.
//
//     Notifs.dismiss(key)        dismisses it: read and closed (click on the card)
//     Notifs.remove(key)         takes it out of history (and closes it)
//     Notifs.invoke(key, id)     runs an action (a button)
//     Notifs.expire(key)         the card ran out of time
//     Notifs.setDnd(true)        do not disturb: nothing shows but critical ones
//     Notifs.quiet               manual (`dnd`) or automatic (`autoReason`) do not disturb
//     Notifs.markRead()          all history read (turns the bell off)
//     Notifs.dismissUnread()     dismisses the unread ones (the panel's "clear all")
//     Notifs.clearHistory()      empties the history
//     Notifs.showPanel(monitor)  opens the panel on that monitor's pill
//     Notifs.toggleStack(app)    expands or collapses an app's stack (cards)
//     Notifs.startReply(key)     opens a card's reply field
//     Notifs.reply(key, text)    sends the inline reply and dismisses it
//
// What you see are the `popups` cards (ListModel: the view walks it with a
// Repeater, so adding one does not recreate the others). Each keeps a copy of
// what it shows, so the exit draws even if the Notification object is gone.
// If the app replaces a notification (replaces_id), Quickshell updates the
// same object without notifying again: its changes are listened to, the card
// updates and counts again (if it was no longer on screen, it shows again).
//
// The history (`history`, another ListModel) holds flat copies, newest to
// oldest, up to `historyLimit`. It survives a shell restart: it is saved to
// ~/.local/state/shell/notifs-history.json (see "Persistence" below). The card
// leaving on its own does not close the notification: the object stays alive
// (`live`) and its buttons work from the panel until it is dismissed, closed
// by the app or dropped from history. A notification stays unread if it
// expired on its own or arrived during do not disturb; one that was clicked,
// answered with a button, dismissed or closed by the app is read. Opening the
// panel marks nothing; asking for history over IPC marks it read.
//
// Cards of the same app stack (the view, NotifsWindow): the newest in front
// and the others peeking behind, with a "+N". `groupKey` says which stack one
// goes to (critical ones never stack); `expandedApps` are the expanded stacks.
// With more than `maxStack` in a stack, the oldest expires; with more than
// `maxPopups` stacks, the one whose newest card is oldest expires.
//
// Replying from the card: if the app offers `inline-reply` (the
// NotificationServer announces it with inlineReplySupported and the
// notification carries hasInlineReply), the card shows "Reply". `replyKey` is
// the card being typed in (0 = none): the window asks for the keyboard on
// demand and that card does not expire.
//
// What leaves history (`remove`, `clearHistory`) is marked `gone` while the
// panel animates it out, and the panel removes it (`_purge`); without a panel
// (`views` at 0) it goes right away.
Singleton {
    id: root

    // Stacks (apps) on screen at once: with one more, the oldest leaves.
    readonly property int maxPopups: 4
    // Cards in one stack: with one more, the stack's oldest leaves.
    readonly property int maxStack: 5
    readonly property int historyLimit: 50

    property bool dnd: false
    // Automatic do not disturb (Ferox 2026-11-19): why it applies now ("" =
    // it does not). shell.qml writes it from Gamer, Clients and Recording:
    // gamer mode ("gamer"), a fullscreen window on the notifications monitor
    // ("fullscreen") or recording ("recording"). It turns off by itself when
    // that ends; it does not touch the manual one (`dnd`).
    property string autoReason: ""
    // No card shows (except critical ones): manual or automatic. The pill
    // shows it (the crossed bell, BarA).
    readonly property bool quiet: dnd || autoReason !== ""
    onQuietChanged: {
        if (quiet)
            _hideLoud();
    }
    // With this true a system sound plays when a card shows
    // (Settings.notifSound, off by default; the sound comes from
    // /usr/share/sounds/freedesktop, not a synthesized one).
    readonly property bool soundOn: Services.Settings.notifSound
    property int sounds: 0
    // Only to test the swipe without a mouse (NotifsIpc `swipeTest`): px.
    property real swipePreview: -1

    // { key, appName, summary, body, image, icon, system, urgency, actions
    //   (JSON), hasDefault, canReply, replyHint, timeout (ms, -1 = holdMs),
    //   serial, leaving }
    readonly property ListModel popups: ListModel {}
    // { key, nid, time, appName, summary, body, icon, system, urgency,
    //   actions (JSON), hasDefault, read, live, gone }
    readonly property ListModel history: ListModel {}
    property int unread: 0
    // Unread ones per app, from the one with the newest to the oldest:
    // [{ app, icon, system, count }] (the lock screen: icon and how many,
    // never the content).
    property var unreadApps: []
    // In history, not counting what is leaving.
    property int kept: 0

    // The panel (NotifPanel): open or not, and on which monitor.
    property bool panelOpen: false
    property string panelScreen: ""
    // Instantiated panels (one per pill): the ones that animate history
    // exits.
    property int views: 0

    // Expanded stacks: group (groupKey) → true.
    property var expandedApps: ({})
    // Same in the panel (NotifPanel): app → true. Emptied when it closes.
    property var panelStacks: ({})
    // The card being replied to (0 = none) and, to test without the app, the
    // last thing "sent" to a simulated one.
    property int replyKey: 0
    property string lastReply: ""

    // For `status`.
    property int received: 0
    property int shown: 0
    property int suppressed: 0

    // key → live Notification (until it closes).
    property var _objects: ({})
    property int _nextKey: 1
    // Icon name → path (Quickshell.iconPath walks the theme on disk).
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

    // Which stack a card goes to: its app; a critical one goes alone.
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
    // Sends the reply (the app gets it via inline-reply) and dismisses the
    // card, like an action button. A simulated one has no app: it lands in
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
    // What was on screen leaves as if it had expired (it stays unread in
    // history), except critical ones.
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
    // The card leaves; the notification stays alive (and unread).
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
        // A non-resident one dismisses itself on invoke; just in case.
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

    // The view reports the card has finished leaving.
    function _drop(key: int) {
        const i = _indexOf(key);
        if (i >= 0)
            popups.remove(i);
    }
    // The panel reports the entry has finished leaving history.
    function _purge(key: int) {
        const i = _entryIndex(key);
        if (i >= 0 && history.get(i).gone) {
            history.remove(i);
            _scheduleSave();
        }
    }

    // Age of an entry for the panel: "now", "5 min ago", "2 h ago" or the
    // date.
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

    // --- Persistence ----------------------------------------------------------

    // History file: run.sh sets it (SHELL_NOTIFS_HISTORY); a test instance
    // points it to /tmp.
    readonly property string _historyEnv: Quickshell.env("SHELL_NOTIFS_HISTORY") || Quickshell.env("SHELL_NOTIFS_HISTORIAL") // lang-check: no
    readonly property string _stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/shell"
    readonly property string historyPath: _historyEnv || (_stateDir + "/notifs-history.json")
    readonly property string _legacyHistoryPath: _stateDir + "/notifs-historial.json" // lang-check: no
    property bool _legacyHistoryTried: false
    // Nothing is written until the file has been read: otherwise a partial
    // history would overwrite the saved one.
    property bool _historyLoaded: false

    Process {
        command: ["mkdir", "-p", root.historyPath.slice(0, root.historyPath.lastIndexOf("/")) || "/"]
        running: true
    }
    FileView {
        id: historyFile

        path: root.historyPath
        // Writes to a temp file and renames it: a cut mid-write does not
        // leave the file half done.
        atomicWrites: true
        printErrors: false
        onLoaded: root._restoreHistory(text())
        onLoadFailed: error => {
            // Missing: empty history, quietly. Any other error (permissions,
            // I/O): a file that could not be read is not written over.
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
    // Batches changes: writes 1 s after the last one.
    Timer {
        id: historySaveTimer

        interval: 1000
        onTriggered: root._saveHistory()
    }
    function _scheduleSave() {
        if (_historyLoaded)
            historySaveTimer.restart();
    }
    // Entries on their way out (gone) are not saved.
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
    // Loads what was saved as copies with no object (live: false, no actions).
    // Goes at the end of `history`: what arrived before the file was read is
    // newer. A corrupt or differently shaped file = empty history, silently.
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

    // --- Arrival --------------------------------------------------------------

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
        // Under do not disturb (manual or automatic) only critical ones pass.
        if (quiet && data.urgency !== 2) {
            suppressed += 1;
            return;
        }
        _pop(key, data);
    }

    // A fake one, with no object or actions (to test without the bus:
    // `notifs simulate`). Enters like any other; the icon is the app's, by its
    // name, if there is one ("Firefox", "Telegram").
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
        // A stack that never got to two starts closed.
        if (_liveIn(group) < 2 && expandedApps[group])
            toggleStack(group);
        popups.insert(0, Object.assign({ key: key, serial: 0, leaving: false }, data));
        shown += 1;
        _chime(data.urgency);
        // What no longer fits leaves: the oldest of a full stack and, with
        // more stacks than slots, the whole stack of the oldest.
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
    // How many cards on screen (not counting the leaving ones) a stack has.
    function _liveIn(group: string): int {
        let n = 0;
        for (let i = 0; i < popups.count; i++) {
            const p = popups.get(i);
            if (!p.leaving && groupKey(p.appName, p.urgency, p.key) === group)
                n += 1;
        }
        return n;
    }

    // What falls off history is closed for real.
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
            // "default" is the click on the card, not a button.
            actions: JSON.stringify(acts.filter(a => a.identifier !== "default").map(a => ({ id: a.identifier, text: a.text }))),
            hasDefault: acts.some(a => a.identifier === "default"),
            canReply: n.hasInlineReply,
            replyHint: n.inlineReplyPlaceholder || "",
            // expireTimeout comes in ms (measured: notify-send -t 2000 gives
            // 2000); -1 or 0 = whatever the server says (holdMs), critical
            // ones too.
            timeout: n.expireTimeout > 0 ? Math.round(n.expireTimeout) : -1
        };
    }
    // What goes into history: the thumbnail only if it is a file (a
    // screenshot), and the body without markup. Actions are valid while the
    // object lives (`live`).
    function _plain(data: var): var {
        return { appName: data.appName, summary: data.summary, body: _stripMarkup(data.body), icon: data.icon, image: data.image.startsWith("file://") ? data.image : "", system: data.system, urgency: data.urgency, actions: data.actions, hasDefault: data.hasDefault };
    }
    function _stripMarkup(s: string): string {
        return s.replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&apos;/g, "'").replace(/&amp;/g, "&");
    }

    // Actions as a JS array (n.actions is a QML list).
    function _actionsOf(n: Notification): var {
        const out = [];
        for (let i = 0; i < n.actions.length; i++)
            out.push(n.actions[i]);
        return out;
    }

    // The notification image: the sender's photo, a screenshot thumbnail
    // (image-data or image-path with a path). A notify-send `-i name` arrives
    // as image-path and Quickshell turns it into image://icon/name even if the
    // theme lacks it: that is not an image but an icon (`_iconOfImage`), so
    // here it gives "".
    function _imageOf(n: Notification): string {
        const image = n.image || "";
        if (image.startsWith("image://icon/")) {
            const name = image.slice(13);
            return name.startsWith("/") ? "file://" + name : "";
        }
        return image.startsWith("/") ? "file://" + image : image;
    }
    // The icon the notification asked for with `-i name`: the most specific
    // one, ahead of the app's. "" if none came, the theme lacks it or it is a
    // path (that is an image: a screenshot thumbnail).
    function _iconOfImage(n: Notification): string {
        const image = n.image || "";
        if (!image.startsWith("image://icon/"))
            return "";
        const name = image.slice(13);
        return name.startsWith("/") ? "" : _resolve(name);
    }

    // The app icon: app_icon (theme name, path or URL), the one of its
    // .desktop (the desktop-entry hint, or what DesktopEntries guesses from
    // the app name), the theme one under the normalized app name
    // (_nameVariants) and finally the one in iconAliases. "" if nothing is
    // found (the view draws the tile with the initial).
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
    // The app name as an icon name: lowercase, with hyphens instead of spaces,
    // joined, and the first word ("CachyOS Update" → cachyos update,
    // cachyos-update, cachyosupdate, cachyos).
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
    // Apps that send no icon the theme has, by normalized name: theme names or
    // paths, in order. CachyOS's reboot notice (cachyos-hooks) arrives as
    // "CachyOS Update" with system-reboot, which Adwaita lacks.
    readonly property var iconAliases: ({
            "cachyos": ["distributor-logo-cachyos", "/usr/share/icons/cachyos.svg", "cachyos-pi"],
            "arch": ["distributor-logo-archlinux", "archlinux-logo"],
            "archlinux": ["distributor-logo-archlinux", "archlinux-logo"]
        })
    // System ones: no app (bare notify-send), uwsm, systemd or the shell
    // itself. They get the system logo instead of whatever icon they send
    // (uwsm sends applications-system).
    readonly property var systemApps: ["", "notify-send", "uwsm", "systemd", "shell", "quickshell", "recording", "capture", "colorpicker",
        // lang-check: legacy-start
        "sistema", "grabacion", "captura"
        // lang-check: legacy-end
    ]
    function _isSystem(appName: string, desktopEntry: string): bool {
        return desktopEntry === "" && systemApps.indexOf(appName.trim().toLowerCase()) >= 0;
    }
    // The symbol (Material Symbols) of a system app's tile: each shell piece
    // has its own; the generic one, the bell, is the last resort (it used to
    // be a chip: "memory", which said nothing).
    readonly property var systemSymbols: ({
            "capture": "photo_camera",
            "recording": "videocam",
            // lang-check: legacy-start
            "captura": "photo_camera",
            "grabacion": "videocam",
            // lang-check: legacy-end
            "colorpicker": "colorize",
            "uwsm": "terminal",
            "systemd": "settings"
        })
    function symbolFor(appName: string): string {
        return systemSymbols[appName.trim().toLowerCase()] ?? "notifications";
    }
    // What reads as the app: "System" if it did not say who it is (bare
    // notify-send gives "notify-send").
    function _appLabel(appName: string, system: bool): string {
        const name = appName.trim();
        return system && (name === "" || name === "notify-send") ? I18n.tr("System") : name;
    }
    // How long a card stays on screen (Ferox 2026-11-19: "sometimes too long,
    // sometimes too short"). 0 = until dismissed:
    //   - a critical one never leaves on its own;
    //   - if the app asks for a time (`expire_timeout`), that one;
    //   - otherwise the Settings minimum (Settings.notifSeconds, 4 s by
    //     default) plus Motion.notifPerWordMs for each word beyond those that
    //     fit in that minimum (Motion.notifFreeWords), up to
    //     Motion.notifMaxMs (or the minimum, if larger); with action buttons,
    //     Motion.notifActionsMs more; the time an app asks for, at most
    //     Motion.notifAppMaxMs.
    function holdMs(timeout: int, urgency: int, summary: string, body: string, hasActions: bool): int {
        if (urgency === 2)
            return 0;
        const base = Services.Settings.notifSeconds * 1000;
        // What the app asks for, never below the Settings minimum nor above the
        // cap (Ferox 2026-11-19: apps asking for 2-3 s went by unseen).
        if (timeout > 0)
            return Math.min(Math.max(timeout, base), Math.max(base, Motion.notifMaxMs));
        const words = _stripMarkup(`${summary} ${body}`).split(/\s+/).filter(w => w !== "").length;
        const extra = Math.max(0, words - Motion.notifFreeWords) * Motion.notifPerWordMs;
        return Math.min(base + extra, Math.max(base, Motion.notifMaxMs)) + (hasActions ? Motion.notifActionsMs : 0);
    }

    // The sound (Settings → Behavior → "Sound on arrival", off by default): one
    // from the freedesktop sound theme already on the system, via pw-play.
    // Only one that shows on screen sounds: under do not disturb, no.
    readonly property string soundDir: "/usr/share/sounds/freedesktop/stereo/"
    function _chime(urgency: int) {
        if (!soundOn)
            return;
        sounds += 1;
        Quickshell.execDetached(["pw-play", soundDir + (urgency === 2 ? "dialog-warning.oga" : "message-new-instant.oga")]);
    }

    // A theme name, path or URL, into something Image can load.
    function _resolve(name: string): string {
        if (name === "")
            return "";
        if (name.startsWith("file://") || name.startsWith("image://"))
            return name;
        if (name.startsWith("/"))
            return "file://" + name;
        if (_icons[name] === undefined)
            _icons[name] = Debug.measure("notifs.icon",() => Quickshell.iconPath(name, true));
        return _icons[name];
    }

    // The app replaced it: to the top of history as unread, and the card
    // updates or shows again.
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
        // The leaving one is still in the model: it goes, and a new one enters on top.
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
        // The app closed it, or Ferox dismissed it: seen.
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

    // The history keys that match `test` (copied: the caller may touch the
    // model).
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
            live.push(`${p.key}${p.leaving ? "(leaving)" : ""}:${p.timeout}ms`); // i18n: no
        }
        return `dnd=${dnd} auto=${autoReason || "-"} sounds=${sounds} visible=${live.join(",") || "-"} history=${kept} unread=${unread} panel=${panelOpen ? panelScreen : "off"} stacks=${Object.keys(expandedApps).join(",") || "-"} panelStacks=${Object.keys(panelStacks).join(",") || "-"} replying=${replyKey || "-"} lastReply=${lastReply || "-"} received=${received} shown=${shown} suppressed=${suppressed}`; // i18n: no
    }

    // SHELL_NOTIFS=0 (run.sh): no server. For a test instance when Ferox's
    // shell already owns the bus name.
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

            onNotification: n => Debug.measure("notifs.arrival",() => root._received(n))
        }
    }

    // "Start in Do not disturb" (Settings, Settings.dndAtStart): only once, when
    // settings.json has been read. Changing it later does not touch the current
    // do not disturb.
    property bool _dndStartApplied: false
    function _applyDndAtStart() {
        if (_dndStartApplied || !Services.Settings.ready)
            return;
        _dndStartApplied = true;
        if (Services.Settings.dndAtStart)
            setDnd(true);
    }
    property Connections _settings: Connections {
        target: Services.Settings

        function onReadyChanged() {
            root._applyDndAtStart();
        }
    }
    Component.onCompleted: _applyDndAtStart()
}
