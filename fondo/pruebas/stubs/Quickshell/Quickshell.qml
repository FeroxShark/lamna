pragma Singleton
import QtQml
QtObject {
    id: root
    readonly property var screens: [dp1]
    property ShellScreen dp1: ShellScreen { name: "DP-1" } // i18n: no
    function env(n: string): string {
        return Fake.envs[n] ?? "";
    }
}
