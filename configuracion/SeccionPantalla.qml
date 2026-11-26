pragma ComponentBehavior: Bound
import QtQuick
import qs.i18n
import qs.theme
import qs.services as Services

// "Pantalla y energía" (Ferox 2026-11-15), según la máquina:
// - Apagado: en la notebook (sin presencia) lo cumple el shell
//   (Services.Reposo): minutos sin uso y "Atenuar antes de apagar". En la PC
//   manda el modo ausente de presencia (Services.Presencia, su propio
//   archivo): sus minutos, con el aviso si apaga antes del bloqueo
//   automático.
// - Energía: el perfil de power-profiles-daemon, solo con batería propia
//   (Services.BateriaPropia; el mismo que cambia el click en el chip).
// - Modo cafeína (Ferox 2026-11-19, Services.Cafeina): pausa el apagado de la
//   pantalla y el bloqueo automático por un rato (30 min, 1 h, 2 h, hasta
//   apagarlo, o un valor libre).
// - Color: luz nocturna y grises (Services.Pantalla), que estaban en
//   Comportamiento.
Flickable {
    id: root

    contentWidth: width
    contentHeight: column.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column

        width: root.width
        spacing: Theme.space.xl

        Tarjeta {
            width: column.width
            title: I18n.tr("Caffeine mode")

            Fila {
                width: column.width
                symbol: "coffee"
                name: I18n.tr("Keep the screen awake")
                detail: !Services.Cafeina.activa ? I18n.tr("Pauses screen blanking and auto-lock; never suspends") : Services.Cafeina.restante < 0 ? I18n.tr("On until you turn it off") : I18n.tr("On, {left} left", { left: Services.Cafeina.etiqueta() })
                interactive: true
                onActivated: Services.Cafeina.alternar()

                Interruptor {
                    objectName: "pantalla.cafeina"
                    checked: Services.Cafeina.activa
                    onToggled: on => Services.Cafeina.alternar()
                }
            }
            Fila {
                width: column.width
                divider: true
                symbol: "timer"
                name: I18n.tr("How long")
                detail: I18n.tr("When time runs out it turns off and normal idle returns")

                Opciones {
                    objectName: "pantalla.cafeinaDuracion"
                    options: ["30", "60", "120", "0"]
                    labels: ({
                            "30": "30 min",
                            "60": "1 h",
                            "120": "2 h",
                            "0": I18n.tr("Until turned off")
                        })
                    current: String(Services.Cafeina.duracion)
                    // Prendido, cambiar el plazo lo reinicia; apagado, solo lo elige.
                    onPicked: name => Services.Cafeina.activa ? Services.Cafeina.activar(parseInt(name)) : Services.Cafeina.duracion = parseInt(name)
                }
            }
            FilaCafeinaLibre {
                width: column.width
                divider: true
            }
        }

        Tarjeta {
            width: column.width
            title: I18n.tr("Screen off")

            // La notebook: lo hace el shell.
            FilaAjuste {
                visible: Services.Reposo.propio
                width: column.width
                prefix: "pantalla"
                setting: "pantallaMinutos"
                symbol: "desktop_access_disabled"
            }
            FilaAjuste {
                visible: Services.Reposo.propio
                width: column.width
                divider: true
                prefix: "pantalla"
                setting: "pantallaAtenuar"
                symbol: "brightness_low"
            }

            // La PC: el modo ausente de presencia (Ferox 2026-10-09). Por
            // debajo del bloqueo automático se avisa, pero se deja.
            Fila {
                readonly property int autolock: Services.Ajustes.autolockMinutes
                readonly property bool early: autolock > 0 && Services.Presencia.ausenteMin < autolock

                visible: !Services.Reposo.propio
                width: column.width
                symbol: "bedtime"
                name: I18n.tr("Away mode")
                detail: early ? I18n.tr("Screens turn off before the lock screen shows up") : I18n.tr("Turns the screens off and frees the GPU; they dim 5 min before. Best set after auto-lock.")
                detailColor: early ? Theme.warning : Theme.textMuted

                Stepper {
                    objectName: "pantalla.ausenteMin"
                    value: Services.Presencia.ausenteMin
                    unit: "min"
                    atMin: Services.Presencia.ausenteMin <= Services.Presencia.steps[0]
                    atMax: Services.Presencia.ausenteMin >= Services.Presencia.steps[Services.Presencia.steps.length - 1]
                    onStepped: dir => Services.Presencia.step(dir)
                }
            }
        }

        Tarjeta {
            visible: Services.BateriaPropia.presente
            width: column.width
            title: I18n.tr("Power")

            Fila {
                width: column.width
                symbol: "bolt"
                name: I18n.tr("Power profile")
                detail: Services.BateriaPropia.perfilFallo || I18n.tr("Also: click the battery in the bar")
                detailColor: Services.BateriaPropia.perfilFallo ? Theme.warning : Theme.textMuted

                Opciones {
                    objectName: "pantalla.perfil"
                    options: Services.BateriaPropia.perfiles.map(p => String(p))
                    labels: {
                        const l = {};
                        for (const p of Services.BateriaPropia.perfiles)
                            l[String(p)] = Services.BateriaPropia.nombreDe(p);
                        return l;
                    }
                    current: String(Services.BateriaPropia.perfil)
                    onPicked: name => Services.BateriaPropia.elegirPerfil(parseInt(name))
                }
            }
        }

        Tarjeta {
            width: column.width
            title: I18n.tr("Color")

            Repeater {
                model: [
                    {
                        name: "nightLight",
                        symbol: "bedtime"
                    },
                    {
                        name: "nightIntensity",
                        symbol: "wb_twilight"
                    },
                    {
                        name: "grayscale",
                        symbol: "filter_b_and_w"
                    },
                    {
                        name: "grayIntensity",
                        symbol: "contrast"
                    }
                ]

                FilaAjuste {
                    required property var modelData
                    required property int index

                    width: column.width
                    divider: index > 0
                    prefix: "pantalla"
                    setting: modelData.name
                    symbol: modelData.symbol
                }
            }
        }
    }
}
