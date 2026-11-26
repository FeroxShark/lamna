pragma Singleton

import QtQuick
import Quickshell
// Un archivo por carpeta del shell y por idioma (ver CLAUDE.md, «Idiomas»).
import "es/settings.js" as EsSettings
import "es/services.js" as EsServices
import "es/debug.js" as EsDebug
import "es/bar.js" as EsBar
import "es/viewer.js" as EsViewer
import "es/wallpaper.js" as EsWallpaper
import "es/clipboard.js" as EsClipboard
import "es/disks.js" as EsDisks
import "es/capture.js" as EsCapture
import "es/shortcuts.js" as EsShortcuts
import "es/lock.js" as EsLock
import "es/notifs.js" as EsNotifs
import "es/mixer.js" as EsMixer
import "es/colorpicker.js" as EsColorpicker
import "es/theme.js" as EsTheme
import "es/recording.js" as EsRecording
import "es/ui.js" as EsUi
import "es/motion.js" as EsMotion
import "es/power.js" as EsPower
import "es/launcher.js" as EsLauncher
import "es/glass.js" as EsGlass
import "es/root.js" as EsRoot

// Los textos de la interfaz en el idioma elegido. Quickshell no carga
// traducciones Qt (.qm, qsTr): no instala un QTranslator ni expone
// retranslate(). Por eso un singleton con diccionarios en JS.
//
// La clave es el texto en inglés: `I18n.tr("Settings")`. El inglés es el
// idioma por defecto y el de respaldo: lo que no está en la tabla del
// idioma elegido sale en inglés. Cambiar `lang` reevalúa todos los bindings
// que llamaron a tr/trn/trc (leen `lang` y `_table`): se ve sin reiniciar.
//
//     I18n.tr("Battery")                                → "Batería"
//     I18n.tr("Automatic: {name}", { name: "DP-1" })    → "Automático: DP-1"
//     I18n.trn("{n} minute", "{n} minutes", 5)          → "5 minutos"
//     I18n.trc("bar shape", "Mode")                     → contexto para
//                                                         homónimos
//     I18n.mark("Clock")  → no traduce: marca una clave para el chequeo y se
//                           traduce después con I18n.tr(variable)
//
// Quién elige el idioma: Services.Ajustes (`idioma` en ajustes.json), por
// un Binding a `lang`. SHELL_IDIOMA lo fija para una instancia de prueba.
Singleton {
    id: root

    property string lang: Quickshell.env("SHELL_LANGUAGE") || Quickshell.env("SHELL_IDIOMA") || "en" // lang-check: no
    readonly property var languages: ["en", "es"]
    // Cada idioma en su propio idioma: no se traduce.
    readonly property var languageNames: ({
            en: "English",
            es: "Español"
        })
    // Para fechas y números (Qt.locale): los nombres de los meses, etc.
    readonly property var locale: Qt.locale(lang === "es" ? "es_AR" : "en_US")

    // idioma → lista de tablas (una por carpeta del shell).
    readonly property var _tables: ({
            es: [EsSettings.strings, EsServices.strings, EsDebug.strings, EsBar.strings, EsViewer.strings, EsWallpaper.strings, EsClipboard.strings, EsDisks.strings, EsCapture.strings, EsShortcuts.strings, EsLock.strings, EsNotifs.strings, EsMixer.strings, EsColorpicker.strings, EsTheme.strings, EsRecording.strings, EsUi.strings, EsMotion.strings, EsPower.strings, EsLauncher.strings, EsGlass.strings, EsRoot.strings]
        })
    readonly property var _table: {
        const merged = {};
        for (const t of _tables[lang] ?? [])
            Object.assign(merged, t);
        return merged;
    }

    function _fill(text, args): string {
        if (!args)
            return text;
        return text.replace(/\{(\w+)\}/g, (m, k) => args[k] !== undefined ? String(args[k]) : m);
    }
    function tr(text, args): string {
        const t = _table[text];
        return _fill(typeof t === "string" && t !== "" ? t : text, args);
    }
    // Plural: inglés y español tienen dos formas (1 y el resto). En la tabla
    // la clave es la forma singular y el valor, [singular, plural]. `{n}` es n.
    function trn(singular, plural, n, args): string {
        const t = _table[singular];
        const forms = Array.isArray(t) && t.length === 2 ? t : [singular, plural];
        return _fill(forms[n === 1 ? 0 : 1], Object.assign({ n: n }, args ?? {}));
    }
    function trc(context, text, args): string {
        const t = _table[context + "\u0004" + text];
        return _fill(typeof t === "string" && t !== "" ? t : text, args);
    }
    // Un número con los decimales y la coma o el punto del idioma.
    function number(value, decimals): string {
        return Number(value).toLocaleString(locale, "f", decimals ?? 0);
    }
    function mark(text): string {
        return text;
    }
}
