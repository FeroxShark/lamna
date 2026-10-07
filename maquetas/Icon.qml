import QtQuick
import QtQuick.Shapes
import qs.theme

// Íconos de las maquetas, dibujados con trazo: todos del mismo grosor
// (SMOOTHNESS §6.5). Son provisorios, hasta que se elija un set.
//
//     Icon { name: "power" }
Shape {
    id: root

    // "power", "restart", "logout", "volume", "apps" o "chevron" (hacia
    // arriba: el botón que despliega la bandeja).
    property string name
    property color color: Theme.text

    // Las rutas están dibujadas en una caja de este tamaño.
    readonly property int box: 16
    readonly property real stroke: 1.5

    readonly property var paths: ({
        power: "M 8 1.75 L 8 7.5 M 4.92 3.94 A 5.5 5.5 0 1 0 11.08 3.94",
        restart: "M 14 8 A 6 6 0 1 1 8 2 C 9.68 2 11.29 2.67 12.49 3.83 L 14 5.33 M 14 2 V 5.33 H 10.67",
        logout: "M 6 14 H 3.33 A 1.33 1.33 0 0 1 2 12.67 V 3.33 A 1.33 1.33 0 0 1 3.33 2 H 6 M 10.67 11.33 L 14 8 L 10.67 4.67 M 14 8 H 6",
        volume: "M 2 6.25 H 4.5 L 8 3.25 V 12.75 L 4.5 9.75 H 2 Z M 10.5 5.75 A 3 3 0 0 1 10.5 10.25 M 12.25 3.75 A 5.5 5.5 0 0 1 12.25 12.25",
        apps: _square(2.25, 2.25) + _square(9.25, 2.25) + _square(2.25, 9.25) + _square(9.25, 9.25),
        chevron: "M 4.5 10 L 8 6.5 L 11.5 10"
    })

    // Cuadrado redondeado de la grilla de "apps".
    function _square(x: real, y: real): string {
        const s = 4.5, r = 1.25, l = s - r * 2;
        return `M ${x + r} ${y} h ${l} a ${r} ${r} 0 0 1 ${r} ${r} v ${l} a ${r} ${r} 0 0 1 ${-r} ${r} h ${-l} a ${r} ${r} 0 0 1 ${-r} ${-r} v ${-l} a ${r} ${r} 0 0 1 ${r} ${-r} Z `;
    }

    // Shape toma como tamaño implícito el rectángulo que ocupan los trazos, no
    // la caja: centrado así, el dibujo (que sale de la caja) queda corrido. El
    // tamaño es la caja, explícito.
    width: box
    height: box
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
        strokeColor: root.color
        strokeWidth: root.stroke
        fillColor: "transparent"
        capStyle: ShapePath.RoundCap
        joinStyle: ShapePath.RoundJoin

        PathSvg {
            path: root.paths[root.name] ?? ""
        }
    }
}
