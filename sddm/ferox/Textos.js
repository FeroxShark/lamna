.pragma library
// Textos del login de SDDM: en inglés, con el español como traducción si
// Qt.locale().name empieza con "es". El greeter no tiene Quickshell ni
// qs.i18n, así que esta tabla es el mecanismo propio. Clave: el texto en
// inglés. Los {marcadores} se reemplazan con los argumentos.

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

function esActivo() {
    return Qt.locale().name.indexOf("es") === 0;
}

function tr(key, args) {
    var s = esActivo() && es[key] !== undefined ? es[key] : key;
    for (var k in args || {})
        s = s.split("{" + k + "}").join(String(args[k]));
    return s;
}
