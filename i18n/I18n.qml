pragma Singleton

import QtQuick
import Quickshell
// One file per shell folder and per language (see CLAUDE.md, "Idiomas").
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

// The interface texts in the chosen language. Quickshell does not load Qt
// translations (.qm, qsTr): it installs no QTranslator nor exposes
// retranslate(). Hence a singleton with dictionaries in JS.
//
// The key is the English text: `I18n.tr("Settings")`. English is the default
// and the fallback language: what is not in the chosen language's table comes
// out in English. Changing `lang` reevaluates every binding that called
// tr/trn/trc (they read `lang` and `_table`): it shows without restarting.
//
//     I18n.tr("Battery")                                → the table entry
//     I18n.tr("Automatic: {name}", { name: "DP-1" })    → {name} filled in
//     I18n.trn("{n} minute", "{n} minutes", 5)          → plural form
//     I18n.trc("bar shape", "Mode")                     → context for
//                                                         homonyms
//     I18n.mark("Clock")  → does not translate: marks a key for the check, to
//                           be translated later with I18n.tr(variable)
//
// Who picks the language: Services.Settings (`language` in settings.json),
// through a Binding to `lang`. SHELL_LANGUAGE fixes it for a test instance.
Singleton {
    id: root

    property string lang: Quickshell.env("SHELL_LANGUAGE") || Quickshell.env("SHELL_IDIOMA") || "en" // lang-check: no
    readonly property var languages: ["en", "es"]
    // Cada idioma en su propio idioma: no se traduce.
    readonly property var languageNames: ({
            en: "English",
            es: "Español"
        })
    // For dates and numbers (Qt.locale): month names and so on.
    readonly property var locale: Qt.locale(lang === "es" ? "es_AR" : "en_US")

    // language → list of tables (one per shell folder).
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
    // Plural: English and Spanish have two forms (1 and the rest). In the table
    // the key is the singular form and the value, [singular, plural]. `{n}` is n.
    function trn(singular, plural, n, args): string {
        const t = _table[singular];
        const forms = Array.isArray(t) && t.length === 2 ? t : [singular, plural];
        return _fill(forms[n === 1 ? 0 : 1], Object.assign({ n: n }, args ?? {}));
    }
    function trc(context, text, args): string {
        const t = _table[context + "\u0004" + text];
        return _fill(typeof t === "string" && t !== "" ? t : text, args);
    }
    // A number with the decimals and the decimal separator of the language.
    function number(value, decimals): string {
        return Number(value).toLocaleString(locale, "f", decimals ?? 0);
    }
    function mark(text): string {
        return text;
    }
}
