# Gyroglide for FreeCAD, installed as an addon by Gyroglide Bridge
# (plans/done/BRIDGE_INSTALLS_PLUGINS.md): FreeCAD runs this file at every
# start of its GUI, and it starts the listener once the GUI is up, so
# nobody has to run the macro after each start. The macro
# Gyroglide.FCMacro still stops and starts it by hand.


def _gyroglide_autostart():
    try:
        import gyroglide_freecad

        gyroglide_freecad.start()
    except Exception as exc:  # FreeCAD must start even if Gyroglide cannot.
        import FreeCAD

        FreeCAD.Console.PrintError("Gyroglide: could not start: %s\n" % exc)


try:
    from PySide import QtCore

    QtCore.QTimer.singleShot(0, _gyroglide_autostart)
except Exception:
    _gyroglide_autostart()
