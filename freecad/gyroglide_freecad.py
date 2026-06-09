"""
Gyroglide FreeCAD Plugin
========================

Receives Gyroglide Motion API v0 JSON frames over UDP and applies
orbital camera motion to the active FreeCAD 3D view.

Target: FreeCAD v1.1.1
"""

import json
import socket
import sys
import time
import math

try:
    import FreeCAD
    import FreeCADGui

    try:
        from PySide import QtCore
    except ImportError:
        try:
            from PySide2 import QtCore
        except ImportError:
            from PySide6 import QtCore

    try:
        from pivy import coin
    except ImportError:
        coin = None

    HAVE_FREECAD = True

except ImportError:
    HAVE_FREECAD = False
    FreeCAD = type(sys)("FreeCAD")
    FreeCADGui = type(sys)("FreeCADGui")
    QtCore = None
    coin = None


# Constants
UDP_PORT = 55732
BUFFER_SIZE = 65535

AXIS_MIN = -350
AXIS_MAX = 350

STALE_MS = 250
GAIN = 0.5
SMOOTH = 0.35
DEADZONE = 3
TICK_MS = 16


def log(m):
    if HAVE_FREECAD:
        FreeCAD.Console.PrintMessage("Gyroglide: {}\n".format(m))
    else:
        print("Gyroglide: {}".format(m))


def log_e(m):
    if HAVE_FREECAD:
        FreeCAD.Console.PrintError("Gyroglide: {}\n".format(m))
    else:
        print("Gyroglide ERROR: {}".format(m))


# ── Motion Frame ──
class MotionFrame:
    def __init__(self):
        self.x = 0
        self.y = 0
        self.z = 0
        self.rx = 0
        self.ry = 0
        self.rz = 0
        self.valid = False

    @staticmethod
    def from_json(data):
        try:
            obj = json.loads(data.decode("utf-8"))
        except Exception:
            return None

        if obj.get("magic") != "GYROGLIDE" or obj.get("version") != 0:
            return None

        f = MotionFrame()

        try:
            for a in ("x", "y", "z", "rx", "ry", "rz"):
                value = int(obj.get(a, 0))
                value = max(AXIS_MIN, min(AXIS_MAX, value))
                setattr(f, a, value)
        except Exception:
            return None

        f.valid = True
        return f

    def is_neutral(self):
        return (
            self.x == 0 and
            self.y == 0 and
            self.z == 0 and
            self.rx == 0 and
            self.ry == 0 and
            self.rz == 0
        )


# ── UDP Receiver ──
class Receiver:
    def __init__(self):
        self.sock = None
        self.running = False
        self.count = 0
        self.errs = 0
        self.last_t = 0.0

    def start(self):
        if self.running:
            return True

        try:
            self.sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            self.sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            self.sock.setblocking(False)
            self.sock.bind(("127.0.0.1", UDP_PORT))
            self.running = True
            log("Receiver listening on 127.0.0.1:{}".format(UDP_PORT))
            return True

        except Exception as e:
            self.running = False

            if self.sock:
                try:
                    self.sock.close()
                except Exception:
                    pass

            self.sock = None
            log_e("bind failed: {}".format(e))
            return False

    def stop(self):
        self.running = False

        if self.sock:
            try:
                self.sock.close()
            except Exception:
                pass

            self.sock = None

        log("Receiver stopped")

    def poll(self):
        if not self.running or not self.sock:
            return None

        latest = None

        while True:
            try:
                data, _addr = self.sock.recvfrom(BUFFER_SIZE)

            except BlockingIOError:
                break

            except socket.error as e:
                err_no = getattr(e, "errno", None)

                # Non-blocking socket has no data available.
                if err_no in (
                    getattr(socket, "EWOULDBLOCK", None),
                    getattr(socket, "EAGAIN", None),
                ):
                    break

                self.errs += 1
                break

            except Exception:
                self.errs += 1
                break

            f = MotionFrame.from_json(data)

            if f:
                self.count += 1
                self.last_t = time.monotonic()
                latest = f
            else:
                self.errs += 1

        return latest

    def stale(self):
        return self.last_t == 0 or (time.monotonic() - self.last_t) * 1000 > STALE_MS


# ── Camera Orbiter ──
class Orbiter:
    """
    Orbits the camera around a stable cached focal point.

    Important FreeCAD 1.1.1 notes:
    - Coin/Pivy SbRotation.getValue() may return four quaternion values.
    - FreeCAD.Rotation(q0, q1, q2, q3) expects x, y, z, w.
    - FreeCAD.Rotation.Q is used here as x, y, z, w.
    """

    def __init__(self):
        self.sm = {"rx": 0.0, "ry": 0.0}

        self._node = None
        self._pos = None
        self._rot = None
        self._fd = None
        self._focal = None

        self._shown_active = False
        self._shown_error = False

    def _get_node(self):
        if not HAVE_FREECAD:
            return None

        if coin is None:
            log_e("pivy.coin not available")
            return None

        try:
            doc = FreeCADGui.ActiveDocument
            if not doc:
                return None

            view = doc.ActiveView
            if not view:
                return None

            return view.getCameraNode()

        except Exception as ex:
            log_e("_get_node: {}".format(ex))
            return None

    @staticmethod
    def _vec_from_coin(v):
        vals = v.getValue() if hasattr(v, "getValue") else v
        return FreeCAD.Vector(float(vals[0]), float(vals[1]), float(vals[2]))

    @staticmethod
    def _fc_rotation_from_coin(sbrot):
        """
        Convert Coin SbRotation to FreeCAD.Rotation.

        This handles the behavior you observed in FreeCAD 1.1.1:
        sbrot.getValue() returns four values.

        Expected quaternion order here is x, y, z, w.
        """
        try:
            vals = sbrot.getValue()

            if hasattr(vals, "__len__") and len(vals) == 4:
                q0 = float(vals[0])
                q1 = float(vals[1])
                q2 = float(vals[2])
                q3 = float(vals[3])
                return FreeCAD.Rotation(q0, q1, q2, q3)

        except Exception:
            pass

        # Fallback for builds exposing axis/angle-style methods.
        try:
            axis = sbrot.getAxis()
            angle_rad = sbrot.getAngle()
            axis_v = Orbiter._vec_from_coin(axis)

            if axis_v.Length < 1e-12:
                return FreeCAD.Rotation()

            return FreeCAD.Rotation(axis_v, math.degrees(float(angle_rad)))

        except Exception as e:
            raise RuntimeError("could not convert Coin rotation: {}".format(e))

    @staticmethod
    def _write_fc_rotation_to_coin(node, fcrot):
        """
        Write a FreeCAD.Rotation back to the Coin camera orientation.

        FreeCAD.Rotation.Q is treated as x, y, z, w here.
        """
        q = fcrot.Q
        node.orientation.setValue([
            float(q[0]),
            float(q[1]),
            float(q[2]),
            float(q[3]),
        ])

    def _clear_cache(self):
        self._node = None
        self._pos = None
        self._rot = None
        self._fd = None
        self._focal = None
        self._shown_active = False

    def _init_state(self, node):
        try:
            self._pos = self._vec_from_coin(node.position.getValue())
            self._rot = self._fc_rotation_from_coin(node.orientation.getValue())
            self._fd = float(node.focalDistance.getValue())

            view_dir = self._rot.multVec(FreeCAD.Vector(0, 0, -1))
            self._focal = self._pos + view_dir * self._fd

            log(
                "cached: pos=({:.1f},{:.1f},{:.1f}) focal=({:.1f},{:.1f},{:.1f}) fd={:.1f}".format(
                    self._pos.x,
                    self._pos.y,
                    self._pos.z,
                    self._focal.x,
                    self._focal.y,
                    self._focal.z,
                    self._fd,
                )
            )

            return True

        except Exception as e:
            if not self._shown_error:
                log_e("init: {}".format(e))
                self._shown_error = True

            self._clear_cache()
            return False

    def _write_state(self, node):
        self._write_fc_rotation_to_coin(node, self._rot)

        if coin is not None:
            node.position.setValue(
                coin.SbVec3f(
                    float(self._pos.x),
                    float(self._pos.y),
                    float(self._pos.z),
                )
            )
        else:
            node.position.setValue([
                float(self._pos.x),
                float(self._pos.y),
                float(self._pos.z),
            ])

    def apply(self, rx, ry):
        node = self._get_node()
        if node is None:
            return

        # If the user changes active document/view/camera, do not keep using
        # stale cached position/orientation/focal data.
        if node is not self._node:
            self._clear_cache()
            self._node = node

        if self._pos is None or self._rot is None or self._focal is None:
            if not self._init_state(node):
                return

        # Smooth input.
        for k, v in (("rx", rx), ("ry", ry)):
            r = float(v)

            if abs(r) < DEADZONE:
                r = 0.0

            self.sm[k] = self.sm[k] * (1.0 - SMOOTH) + r * SMOOTH

        dt = TICK_MS / 1000.0

        # Adjust signs here if the physical controller feels inverted.
        pitch_deg = self.sm["rx"] * GAIN * dt
        yaw_deg = self.sm["ry"] * GAIN * dt

        if abs(pitch_deg) < 1e-7 and abs(yaw_deg) < 1e-7:
            return

        try:
            # CAD-like orbit:
            # - yaw around global Z
            # - pitch around the camera's local right axis
            yaw = FreeCAD.Rotation(FreeCAD.Vector(0, 0, 1), yaw_deg)

            right = self._rot.multVec(FreeCAD.Vector(1, 0, 0))
            if right.Length < 1e-12:
                right = FreeCAD.Vector(1, 0, 0)

            pitch = FreeCAD.Rotation(right, pitch_deg)

            inc = yaw.multiply(pitch)

            offset = self._pos - self._focal
            self._pos = self._focal + inc.multVec(offset)
            self._rot = inc.multiply(self._rot)

            self._write_state(node)

            if not self._shown_active:
                self._shown_active = True
                log("orbit active")

        except Exception as e:
            if not self._shown_error:
                log_e("orbit: {}".format(e))
                self._shown_error = True

            self._clear_cache()

    def reset(self):
        for k in self.sm:
            self.sm[k] = 0.0

    def recache(self):
        """
        Call this after fitAll(), manual view navigation, or changing views
        if you want Gyroglide to orbit around the newly visible target.
        """
        self.reset()
        self._clear_cache()


# ── Controller ──
class Controller(QtCore.QObject):
    def __init__(self):
        super().__init__()

        self.recv = Receiver()
        self.orb = Orbiter()
        self.running = False

        self._dc = 0
        self._last = None

        self._timer = QtCore.QTimer(self)
        self._timer.setInterval(TICK_MS)
        self._timer.timeout.connect(self.tick)

    def start(self):
        if self.running:
            return

        if not self.recv.start():
            return

        self.running = True
        log("Controller started")
        self._timer.start()

    def stop(self):
        self.running = False

        if hasattr(self, "_timer") and self._timer:
            self._timer.stop()

        self.orb.reset()
        self.recv.stop()

        log("Controller stopped")

    def tick(self):
        if not self.running:
            return

        f = self.recv.poll()

        if f:
            self._last = f
            self.orb.apply(f.rx, f.ry)

        elif self.recv.stale() and self._last and not self._last.is_neutral():
            self._last = MotionFrame()
            self._last.valid = True
            self.orb.reset()

        self._dc += 1

        if self._dc >= 60:
            self._dc = 0

            rx = "N/A"
            ry = "N/A"

            if self._last:
                rx = str(self._last.rx)
                ry = str(self._last.ry)

            log(
                "recv: frames={} errors={} rx={} ry={}".format(
                    self.recv.count,
                    self.recv.errs,
                    rx,
                    ry,
                )
            )


# ── Entry ──
_ctl = None


def start():
    global _ctl

    if _ctl:
        if _ctl.running:
            _ctl.stop()
        _ctl = None

    if not HAVE_FREECAD:
        print("Not in FreeCAD")
        return

    if not FreeCADGui.ActiveDocument:
        log_e("Open a document first")
        return

    _ctl = Controller()
    _ctl.start()


def stop():
    global _ctl

    if _ctl:
        _ctl.stop()
        _ctl = None


def toggle():
    global _ctl

    if _ctl and _ctl.running:
        log("Stopping...")
        stop()
    else:
        start()


def recache():
    """
    Optional helper for the FreeCAD console:

        Gyroglide.recache()

    Use after manual view movement, fitAll(), or view preset changes.
    """
    if _ctl:
        _ctl.orb.recache()


if __name__ == "__main__":
    toggle()
