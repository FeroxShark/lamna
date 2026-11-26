pragma Singleton
import QtQml
QtObject {
    enum Err { Ok, FileNotFound }
    function toString(e): string { return "error" + e; }
}
