import QtQuick

// Un resorte parametrizado como SwiftUI (SMOOTHNESS §3.1), con masa 1.
// Los valores viven en Motion; acá solo está la conversión.
QtObject {
    // Segundos que tarda en llegar, a ojo. Más chico = más veloz.
    property real response: 0.25
    // 1 = sin rebote. Menos de 0.7 está prohibido salvo pedido explícito.
    property real dampingRatio: 1.0

    readonly property real omega: 2 * Math.PI / response
    readonly property real stiffness: omega * omega
    readonly property real damping: 2 * dampingRatio * omega
}
