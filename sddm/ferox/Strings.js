.pragma library
// SDDM login texts: English, with Spanish as the translation if
// Qt.locale().name starts with "es". The greeter has neither Quickshell nor
// qs.i18n, so this table is its own mechanism. Key: the English text.
// {placeholders} are replaced with the arguments.

// i18n: off
var es = {
    "Incorrect password": "Contraseña incorrecta",
    "dddd, MMMM d": "dddd d 'de' MMMM",
    "Password": "Contraseña",
    "Password for {name}": "Contraseña de {name}",
    "Verifying…": "Verificando…",
    "Caps Lock on": "Bloq Mayús activado",
    "Tap again to restart": "Tocá de nuevo para reiniciar",
    "Tap again to power off": "Tocá de nuevo para apagar"
};
// i18n: on

function isSpanish() {
    return Qt.locale().name.indexOf("es") === 0;
}

function tr(key, args) {
    var s = isSpanish() && es[key] !== undefined ? es[key] : key;
    for (var k in args || {})
        s = s.split("{" + k + "}").join(String(args[k]));
    return s;
}
