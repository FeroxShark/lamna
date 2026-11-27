import QtQuick

// A spring parameterized like SwiftUI's (SMOOTHNESS §3.1), with mass 1.
// The values live in Motion; here there is only the conversion.
QtObject {
    // Seconds it takes to arrive, by eye. Smaller = faster.
    property real response: 0.25
    // 1 = no bounce. Below 0.7 is forbidden unless explicitly asked for.
    property real dampingRatio: 1.0

    readonly property real omega: 2 * Math.PI / response
    readonly property real stiffness: omega * omega
    readonly property real damping: 2 * dampingRatio * omega
}
