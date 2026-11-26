pragma Singleton

import QtQuick
import Quickshell
// Un archivo por carpeta del shell y por idioma (ver CLAUDE.md, «Idiomas»).
import "es/configuracion.js" as EsConfiguracion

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

    property string lang: Quickshell.env("SHELL_IDIOMA") || "en"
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
            es: [EsConfiguracion.strings]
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
