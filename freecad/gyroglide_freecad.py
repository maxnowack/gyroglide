"""
gyroglide_freecad.py

Gyroglide FreeCAD macro module.

Behavior (Gyroglide Motion Protocol v1,
docs/adr/0004-motion-frames-carry-screen-space-velocities.md):
- Every frame states how fast the model on screen should move right now:
  rotation about the screen's right/up/out axes, pan right/up, zoom in.
- The GUI timer integrates the latest speeds against the *current* camera,
  scaled by the real time since its last tick. A new frame replaces the
  speeds; a neutral frame stops; a stream silent for STALE_PACKET_SECONDS
  counts as stopped.
- Rotation orbits the camera's focal point. By default it is free: the
  model turns about the screen's right, up and out axes at once, with no
  lock at the poles (docs/adr/0006-rotation-is-free-by-default.md). With
  TURNTABLE on, rotation about the screen's up axis turns about the
  world's up axis and tipping stops short of the poles instead.
- `buttons` carries one-shot view commands: fit all, the standard views
  and "level the horizon" (docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md).
- Snapping: while a stream runs, a view direction entering the
  SNAP_CONE_DEGREES cone of a standard view reports a `detent` back to the
  frame's sender, and leaving it an `exit`; when the stream ends there (no
  frame for STALE_PACKET_SECONDS; a held, still phone sends zero frames and
  does not end it), the view snaps onto it and reports `snapped`
  (docs/adr/0009-receivers-report-view-feedback-back-through-the-bridge.md).

Expected wrapper:

    import sys, os, importlib
    d = os.path.dirname(os.path.abspath(__file__))
    if d not in sys.path: sys.path.append(d)
    if "gyroglide_freecad" in sys.modules:
        old = sys.modules["gyroglide_freecad"]
        if hasattr(old, "_ctl") and old._ctl and old._ctl.running:
            try: old._ctl.stop()
            except: pass
        importlib.reload(sys.modules["gyroglide_freecad"])
    else:
        import gyroglide_freecad
    from gyroglide_freecad import toggle
    toggle()

Console helpers:

    start()
    stop()
    toggle()
    status()
    debug()
    tail_log()
    clear_log()
    send_test_packet(ry=15)    # one frame: 30 deg/s for STALE_PACKET_SECONDS
    send_zero_test_packet()
"""

from __future__ import annotations

import json
import math
import os
import socket
import threading
import time
import traceback


try:
    import FreeCAD
except Exception:
    FreeCAD = None

try:
    import FreeCADGui
except Exception:
    FreeCADGui = None

try:
    from pivy import coin
except Exception:
    coin = None

try:
    from PySide2 import QtCore
except Exception:
    try:
        from PySide import QtCore
    except Exception:
        QtCore = None


DEFAULT_HOST = "0.0.0.0"
DEFAULT_PORT = 55732

PROTOCOL_VERSION = 1

# `buttons` bits (docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md):
# a command runs once when its bit rises from one frame to the next.
BUTTON_FIT_ALL = 1 << 0
BUTTON_VIEW_FRONT = 1 << 1
BUTTON_VIEW_BACK = 1 << 2
BUTTON_VIEW_LEFT = 1 << 3
BUTTON_VIEW_RIGHT = 1 << 4
BUTTON_VIEW_TOP = 1 << 5
BUTTON_VIEW_BOTTOM = 1 << 6
BUTTON_VIEW_ISOMETRIC = 1 << 7
BUTTON_LEVEL = 1 << 8

# Standard views in FreeCAD's Z-up world: (view direction, screen up).
# The view direction points from the camera to the model.
_ISO_DIRECTION = (-1.0 / math.sqrt(3.0), 1.0 / math.sqrt(3.0), -1.0 / math.sqrt(3.0))
STANDARD_VIEWS = {
    "front": ((0.0, 1.0, 0.0), (0.0, 0.0, 1.0)),
    "back": ((0.0, -1.0, 0.0), (0.0, 0.0, 1.0)),
    "left": ((1.0, 0.0, 0.0), (0.0, 0.0, 1.0)),
    "right": ((-1.0, 0.0, 0.0), (0.0, 0.0, 1.0)),
    "top": ((0.0, 0.0, -1.0), (0.0, 1.0, 0.0)),
    "bottom": ((0.0, 0.0, 1.0), (0.0, -1.0, 0.0)),
    "isometric": (_ISO_DIRECTION, (-1.0 / math.sqrt(6.0), 1.0 / math.sqrt(6.0), 2.0 / math.sqrt(6.0))),
}
VIEW_BUTTONS = (
    (BUTTON_VIEW_FRONT, "front"),
    (BUTTON_VIEW_BACK, "back"),
    (BUTTON_VIEW_LEFT, "left"),
    (BUTTON_VIEW_RIGHT, "right"),
    (BUTTON_VIEW_TOP, "top"),
    (BUTTON_VIEW_BOTTOM, "bottom"),
    (BUTTON_VIEW_ISOMETRIC, "isometric"),
    (BUTTON_LEVEL, "level"),
)

# Snapping: the cone around a face view or one of the eight isometric
# corners in which the App feels a detent and a stop snaps the view.
SNAP_ENABLED = True
SNAP_CONE_DEGREES = 6.0
# A view command or a snap turns the view over this long instead of jumping.
VIEW_ANIMATION_SECONDS = 0.25

# Wire units (ADR 0004). One count on the wire is:
WIRE_DEGREES_PER_SECOND = 2.0  # rx, ry, rz
WIRE_HEIGHTS_PER_SECOND = 0.01  # x, y: visible heights per second
WIRE_EFOLDS_PER_SECOND = 0.01  # z: zoom e-folds per second
WIRE_AXIS_LIMIT = 350.0

# User tuning: multipliers on top of the wire units.
ROTATION_SPEED_SCALE = 1.0
PAN_SPEED_SCALE = 1.0
ZOOM_SPEED_SCALE = 1.0

# Free rotation is the default (ADR 0006). Turntable instead: screen-up
# rotation turns about the world's up axis, roll turns the view about its
# own axis, and the view never tips over the pole (ADR 0005).
TURNTABLE = False
WORLD_UP = (0.0, 0.0, 1.0)
POLE_MARGIN_DEGREES = 1.0

GUI_TIMER_INTERVAL_MS = 16
# A late GUI tick (FreeCAD busy) never moves the view by more than this.
MAX_TICK_SECONDS = 0.05

HEARTBEAT_SECONDS = 3.0
STALE_PACKET_SECONDS = 0.15

LOG_TO_FILE = True
LOG_EVERY_PACKET = False
LOG_EVERY_APPLY = False

FALLBACK_FOCAL_DISTANCE = 100.0
MIN_FOCAL_DISTANCE = 1e-6
ZERO_EPSILON = 1e-9

_ctl = None


def _module_dir():
    try:
        return os.path.dirname(os.path.abspath(__file__))
    except Exception:
        return os.getcwd()


LOG_PATH = os.path.join(_module_dir(), "gyroglide_freecad.log")

ZERO_VELOCITY = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)


class GyroglideController:
    def __init__(self):
        self.running = False
        self.host = DEFAULT_HOST
        self.port = DEFAULT_PORT

        self._sock = None
        self._thread = None
        self._timer = None
        self._lock = threading.RLock()

        self._velocity = ZERO_VELOCITY
        self._last_packet = None
        self._last_packet_at = None
        self._last_tick_at = None
        self._last_buttons = 0
        self._fit_all_requested = False
        self._view_requested = None
        self._feedback_addr = None
        self._moving = False
        self._detent = None
        self._animation = None

        self._last_error = None
        self._last_apply_error = None
        self._last_udp_error = None
        self._last_heartbeat_at = 0.0

        self._packets_received = 0
        self._packets_parsed = 0
        self._packets_bad = 0
        self._applies_ok = 0
        self._applies_failed = 0
        self._udp_errors = 0
        self._timer_ticks = 0
        self._started_at = None

    def start(self, host=DEFAULT_HOST, port=DEFAULT_PORT):
        with self._lock:
            if self.running:
                _msg("Gyroglide already running on %s:%s" % (self.host, self.port))
                return True

            self.host = host
            self.port = int(port)
            self._reset_runtime_state()

            _log("=== Gyroglide start requested ===")
            _log("Log path: %s" % LOG_PATH)

            if not _freecad_gui_ready():
                self._last_error = "FreeCAD GUI / active 3D view is not available."
                _err(self._last_error)
                _log(self._last_error)
                return False

            if QtCore is None:
                self._last_error = "PySide/PySide2 QtCore is not available; cannot run GUI timer."
                _err(self._last_error)
                _log(self._last_error)
                return False

            try:
                self._sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                self._sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
                self._sock.bind((self.host, self.port))
                self._sock.settimeout(0.1)
            except Exception as exc:
                self._last_error = "Could not bind UDP socket on %s:%s: %s" % (
                    self.host,
                    self.port,
                    exc,
                )
                _err(self._last_error)
                _log(self._last_error)
                self._cleanup_socket()
                return False

            self.running = True

            self._thread = threading.Thread(target=self._udp_loop, name="GyroglideUDP")
            self._thread.daemon = True
            self._thread.start()

            self._start_gui_timer()

            _msg("Gyroglide started on UDP %s:%s" % (self.host, self.port))
            _log("Started on UDP %s:%s" % (self.host, self.port))
            return True

    def _reset_runtime_state(self):
        self._velocity = ZERO_VELOCITY
        self._last_packet = None
        self._last_packet_at = None
        self._last_tick_at = None
        self._last_buttons = 0
        self._fit_all_requested = False
        self._view_requested = None
        self._feedback_addr = None
        self._moving = False
        self._detent = None
        self._animation = None
        self._last_error = None
        self._last_apply_error = None
        self._last_udp_error = None
        self._packets_received = 0
        self._packets_parsed = 0
        self._packets_bad = 0
        self._applies_ok = 0
        self._applies_failed = 0
        self._udp_errors = 0
        self._timer_ticks = 0
        self._last_heartbeat_at = time.time()
        self._started_at = time.time()

    def stop(self):
        with self._lock:
            if not self.running:
                _msg("Gyroglide already stopped")
                return True

            _log("=== Gyroglide stop requested ===")
            self.running = False
            self._velocity = ZERO_VELOCITY
            self._cleanup_socket()

        self._stop_gui_timer()

        th = self._thread
        if th and th.is_alive():
            try:
                th.join(timeout=0.5)
            except Exception:
                pass

        self._thread = None
        _msg("Gyroglide stopped")
        _log("Stopped. Final status: %s" % self._status_dict())
        return True

    def toggle(self, host=DEFAULT_HOST, port=DEFAULT_PORT):
        if self.running:
            return self.stop()
        return self.start(host=host, port=port)

    def status(self):
        s = self._status_dict()
        _msg("Gyroglide status: %s" % s)
        _log("Status requested: %s" % s)
        return s

    def debug(self):
        s = self._status_dict()
        text = "Gyroglide debug\n" + "\n".join(
            "  %s: %s" % (key, s[key]) for key in sorted(s)
        )
        _msg(text)
        _log(text)
        return s

    def _status_dict(self):
        now = time.time()
        uptime = None
        if self._started_at:
            uptime = max(0.0, now - self._started_at)

        seconds_since_last_packet = None
        if self._last_packet_at is not None:
            seconds_since_last_packet = max(0.0, now - self._last_packet_at)

        with self._lock:
            velocity = self._velocity
            last_packet = self._last_packet

        return {
            "running": self.running,
            "host": self.host,
            "port": self.port,
            "log_path": LOG_PATH,
            "protocol_version": PROTOCOL_VERSION,
            "packets_received": self._packets_received,
            "packets_parsed": self._packets_parsed,
            "packets_bad": self._packets_bad,
            "udp_errors": self._udp_errors,
            "timer_ticks": self._timer_ticks,
            "applies_ok": self._applies_ok,
            "applies_failed": self._applies_failed,
            "velocity": velocity,
            "stream_stale": _is_stale(self._last_packet_at, now),
            "seconds_since_last_packet": seconds_since_last_packet,
            "last_packet": last_packet,
            "last_error": self._last_error,
            "last_udp_error": self._last_udp_error,
            "last_apply_error": self._last_apply_error,
            "uptime_seconds": uptime,
            "turntable": TURNTABLE,
            "gui_timer_active": self._timer is not None,
            "qt_available": QtCore is not None,
        }

    def _start_gui_timer(self):
        self._stop_gui_timer()

        try:
            self._timer = QtCore.QTimer()
            self._timer.setInterval(int(GUI_TIMER_INTERVAL_MS))
            self._timer.timeout.connect(self._on_gui_timer)
            self._timer.start()
            _log("GUI timer started, interval=%sms" % GUI_TIMER_INTERVAL_MS)
        except Exception as exc:
            self._timer = None
            self._last_error = "Could not start GUI timer: %s" % exc
            _err(self._last_error)
            _log(self._last_error)
            _log(traceback.format_exc())
            raise

    def _stop_gui_timer(self):
        timer = self._timer
        self._timer = None
        if timer is not None:
            try:
                timer.stop()
            except Exception:
                pass
            try:
                timer.timeout.disconnect()
            except Exception:
                pass
            _log("GUI timer stopped")

    def _on_gui_timer(self):
        self._timer_ticks += 1

        if not self.running:
            return

        now = time.time()
        if now - self._last_heartbeat_at >= HEARTBEAT_SECONDS:
            self._last_heartbeat_at = now
            _log("Heartbeat: %s" % self._status_dict())

        dt = _tick_seconds(self._last_tick_at, now)
        self._last_tick_at = now

        with self._lock:
            velocity = self._velocity
            last_packet_at = self._last_packet_at
            fit_all = self._fit_all_requested
            self._fit_all_requested = False
            view_requested = self._view_requested
            self._view_requested = None

        if fit_all:
            self._animation = None
            _fit_all()

        if view_requested is not None:
            self._start_view_animation(view_requested, now)

        if _is_stale(last_packet_at, now) or _is_zero_velocity(velocity) or dt <= 0.0:
            # Only the end of the stream snaps: zero frames while the thumb
            # still holds are a pause, not a release.
            if self._moving and _is_stale(last_packet_at, now):
                self._moving = False
                self._on_stream_stopped(now)
            self._step_animation(now)
            return

        self._animation = None
        if self._apply_velocity(velocity, dt):
            self._track_detent()

    def _start_view_animation(self, name, now):
        cam = _get_camera()
        if cam is None:
            return
        try:
            pose = _read_camera_pose(cam)
            target = _view_command_pose(pose, name)
        except Exception as exc:
            _log("Could not compute view %s: %s" % (name, exc))
            return
        _log("View %s" % name)
        self._animation = (pose, target, now)
        self._step_animation(now)

    def _step_animation(self, now):
        if self._animation is None:
            return
        start, target, started_at = self._animation
        t = 1.0 if VIEW_ANIMATION_SECONDS <= 0.0 else (now - started_at) / VIEW_ANIMATION_SECONDS
        if t >= 1.0:
            t = 1.0
            self._animation = None
        cam = _get_camera()
        if cam is None:
            self._animation = None
            return
        try:
            _write_camera_pose(cam, _interpolate_pose(start, target, _ease(t)))
            _redraw()
        except Exception as exc:
            self._animation = None
            _log("Could not animate the view: %s" % exc)

    def _track_detent(self):
        """Report a detent when the view enters a standard view's cone mid-stream, an exit when it leaves."""
        if not SNAP_ENABLED:
            return
        cam = _get_camera()
        if cam is None:
            return
        name = _snap_candidate(_read_camera_pose(cam), SNAP_CONE_DEGREES)
        if not self._moving:
            # A stream that starts inside a cone feels nothing until it leaves it.
            self._moving = True
            self._detent = name
            return
        if name != self._detent:
            if self._detent is not None:
                self._send_feedback("exit", self._detent)
            if name is not None:
                self._send_feedback("detent", name)
        self._detent = name

    def _on_stream_stopped(self, now):
        name = self._detent
        self._detent = None
        if not SNAP_ENABLED or name is None:
            return
        cam = _get_camera()
        if cam is None:
            return
        try:
            pose = _read_camera_pose(cam)
            target = _snapped_pose(pose)
        except Exception as exc:
            _log("Could not snap: %s" % exc)
            return
        if target is None:
            return
        _log("Snapped to %s" % name)
        self._animation = (pose, target, now)
        self._step_animation(now)
        self._send_feedback("snapped", name)

    def _send_feedback(self, event, view):
        """One feedback datagram to the address the frames come from; never blocks."""
        sock, addr = self._sock, self._feedback_addr
        if sock is None or addr is None:
            return
        try:
            sock.sendto(_feedback_datagram(event, view), addr)
        except OSError as exc:
            _log("Could not send feedback: %s" % exc)

    def _apply_velocity(self, velocity, dt):
        try:
            cam = _get_camera()
            if cam is None:
                self._applies_failed += 1
                self._last_apply_error = "No active camera found while applying motion."
                self._last_error = self._last_apply_error
                _log(self._last_apply_error)
                return False

            pose = _read_camera_pose(cam)
            new_pose = _integrate_camera_pose(pose, velocity, dt)
            _write_camera_pose(cam, new_pose)
            _redraw()

            self._applies_ok += 1
            self._last_apply_error = None
            if LOG_EVERY_APPLY:
                _log("Apply ok dt=%.4f velocity=%s pose=%s" % (dt, velocity, new_pose))
            return True

        except Exception as exc:
            self._applies_failed += 1
            self._last_apply_error = "Could not apply camera motion: %s" % exc
            self._last_error = self._last_apply_error
            _err(self._last_apply_error)
            _log(self._last_apply_error)
            _log(traceback.format_exc())
            return False

    def _udp_loop(self):
        _log("UDP thread started")
        while self.running:
            try:
                sock = self._sock
                if sock is None:
                    time.sleep(0.05)
                    continue

                try:
                    data, addr = sock.recvfrom(4096)
                except socket.timeout:
                    continue
                except OSError as exc:
                    if self.running:
                        self._udp_errors += 1
                        self._last_udp_error = "UDP socket OSError: %s" % exc
                        self._last_error = self._last_udp_error
                        _log(self._last_udp_error)
                    break

                if not data:
                    continue

                self._packets_received += 1
                packet_text = data.decode("utf-8", "replace").strip()
                wire = _parse_packet(packet_text)

                if wire is None:
                    self._packets_bad += 1
                    self._last_error = "Ignored unparsable packet: %r" % packet_text
                    if self._packets_bad <= 5 or self._packets_bad % 50 == 0:
                        _err(self._last_error)
                        _log(self._last_error)
                    continue

                self._packets_parsed += 1
                velocity = _velocity_from_wire(wire)
                buttons = _parse_buttons(packet_text)

                with self._lock:
                    if _rose(self._last_buttons, buttons, BUTTON_FIT_ALL):
                        self._fit_all_requested = True
                        _log("Fit all requested")
                    for bit, name in VIEW_BUTTONS:
                        if _rose(self._last_buttons, buttons, bit):
                            self._view_requested = name
                    self._last_buttons = buttons
                    self._feedback_addr = addr
                    self._velocity = velocity
                    self._last_packet = packet_text
                    self._last_packet_at = time.time()

                if LOG_EVERY_PACKET:
                    _log("Packet velocity=%s text=%r" % (velocity, packet_text))

            except Exception as exc:
                self._udp_errors += 1
                self._last_udp_error = "UDP loop error: %s" % exc
                self._last_error = self._last_udp_error
                _err(self._last_udp_error)
                _log(self._last_udp_error)
                _log(traceback.format_exc())
                time.sleep(0.05)

        _log("UDP thread exited")

    def _cleanup_socket(self):
        sock = self._sock
        self._sock = None
        if sock is not None:
            try:
                sock.close()
            except Exception:
                pass


def _controller():
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl


def start(host=DEFAULT_HOST, port=DEFAULT_PORT):
    return _controller().start(host=host, port=port)


def stop():
    return _controller().stop()


def toggle(host=DEFAULT_HOST, port=DEFAULT_PORT):
    return _controller().toggle(host=host, port=port)


def recache():
    """Kept for muscle memory; protocol v1 moves the current camera, so there is nothing to cache."""
    _msg("Gyroglide: recache() is no longer needed; motion always starts from the current view.")
    return True


def commit():
    """Kept for muscle memory; protocol v1 keeps no neutral pose, so there is nothing to commit."""
    _msg("Gyroglide: commit() is no longer needed; the view stays where the motion left it.")
    return True


def status():
    return _controller().status()


def debug():
    return _controller().debug()


def tail_log(lines=80):
    try:
        with open(LOG_PATH, "r", encoding="utf-8") as f:
            all_lines = f.readlines()
        out = "".join(all_lines[-int(lines):])
        _msg(out if out else "(log is empty)")
        return out
    except Exception as exc:
        _err("Could not read log %s: %s" % (LOG_PATH, exc))
        return ""


def clear_log():
    try:
        with open(LOG_PATH, "w", encoding="utf-8") as f:
            f.write("")
        _msg("Cleared log: %s" % LOG_PATH)
        return True
    except Exception as exc:
        _err("Could not clear log: %s" % exc)
        return False


def send_test_packet(
    rx=0.0,
    ry=15.0,
    rz=0.0,
    x=0.0,
    y=0.0,
    z=0.0,
    host="127.0.0.1",
    port=DEFAULT_PORT,
):
    """Send one v1 frame in wire counts; it moves the view for STALE_PACKET_SECONDS."""
    payload = json.dumps(
        {
            "magic": "GYROGLIDE",
            "version": PROTOCOL_VERSION,
            "source": "manual",
            "rx": rx,
            "ry": ry,
            "rz": rz,
            "x": x,
            "y": y,
            "z": z,
        }
    ).encode("utf-8")

    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    try:
        s.sendto(payload, (host, int(port)))
    finally:
        s.close()

    _msg("Gyroglide sent test packet to %s:%s -> %s" % (host, port, payload.decode("utf-8")))
    return True


def send_zero_test_packet(host="127.0.0.1", port=DEFAULT_PORT):
    return send_test_packet(ry=0.0, host=host, port=port)


# ---------------------------------------------------------------------------
# Packets (pure)
# ---------------------------------------------------------------------------


def _parse_packet(text):
    """Return the six wire axes (rx, ry, rz, x, y, z), or None.

    Accepts a v1 JSON object, and for console tests a JSON array or a
    comma-separated line of three or six numbers. A JSON object that names
    a version other than PROTOCOL_VERSION is refused: a v0 frame carries
    absolute angles, which read as speeds would spin the view.
    """
    text = text.strip()
    if not text:
        return None

    try:
        obj = json.loads(text)
    except Exception:
        obj = None

    if isinstance(obj, dict):
        return _wire_from_dict(obj)

    if isinstance(obj, list):
        values = obj
    elif obj is None:
        values = [p.strip() for p in text.replace(";", ",").split(",")]
    else:
        return None

    try:
        numbers = [float(v) for v in values]
    except Exception:
        return None

    if len(numbers) >= 6:
        return _clamp_wire(tuple(numbers[:6]))
    if len(numbers) >= 3:
        return _clamp_wire((numbers[0], numbers[1], numbers[2], 0.0, 0.0, 0.0))
    return None


def _wire_from_dict(obj):
    if "version" in obj:
        try:
            if int(obj["version"]) != PROTOCOL_VERSION:
                return None
        except Exception:
            return None

    try:
        values = tuple(float(obj.get(key, 0.0)) for key in ("rx", "ry", "rz", "x", "y", "z"))
    except Exception:
        return None

    if not all(math.isfinite(v) for v in values):
        return None
    return _clamp_wire(values)


def _parse_buttons(text):
    """The `buttons` bitmask of a JSON frame; 0 for any other shape or value."""
    try:
        obj = json.loads(text)
        value = obj.get("buttons", 0) if isinstance(obj, dict) else 0
        if isinstance(value, bool) or not isinstance(value, int) or value < 0:
            return 0
        return value
    except Exception:
        return 0


def _rose(previous, current, bit):
    return bool(current & bit) and not (previous & bit)


def _clamp_wire(values):
    if not all(math.isfinite(v) for v in values):
        return None
    return tuple(_clamp(v, -WIRE_AXIS_LIMIT, WIRE_AXIS_LIMIT) for v in values)


def _velocity_from_wire(wire):
    """Wire counts → (deg/s, deg/s, deg/s, heights/s, heights/s, e-folds/s)."""
    rx, ry, rz, x, y, z = wire
    rot = WIRE_DEGREES_PER_SECOND * ROTATION_SPEED_SCALE
    pan = WIRE_HEIGHTS_PER_SECOND * PAN_SPEED_SCALE
    zoom = WIRE_EFOLDS_PER_SECOND * ZOOM_SPEED_SCALE
    return (rx * rot, ry * rot, rz * rot, x * pan, y * pan, z * zoom)


def _is_zero_velocity(velocity):
    return all(abs(v) <= ZERO_EPSILON for v in velocity)


def _is_stale(last_packet_at, now):
    return last_packet_at is None or now - last_packet_at > STALE_PACKET_SECONDS


def _tick_seconds(last_tick_at, now):
    if last_tick_at is None:
        return GUI_TIMER_INTERVAL_MS / 1000.0
    return _clamp(now - last_tick_at, 0.0, MAX_TICK_SECONDS)


# ---------------------------------------------------------------------------
# Camera integration (pure; poses are plain tuples)
# ---------------------------------------------------------------------------
#
# A pose is a dict:
#   position      (x, y, z)
#   orientation   quaternion (x, y, z, w), Coin's convention: it rotates the
#                 camera's local frame (looks down -Z, up +Y) into the world
#   focal_distance
#   ortho         True for an orthographic camera
#   height        visible height of an orthographic camera (else None)
#   height_angle  vertical field of view of a perspective camera, radians


def _integrate_camera_pose(pose, velocity, dt):
    rx, ry, rz, vx, vy, vz = velocity
    position = pose["position"]
    orientation = pose["orientation"]
    distance = max(float(pose["focal_distance"]), MIN_FOCAL_DISTANCE)

    forward = _q_rotate(orientation, (0.0, 0.0, -1.0))
    focal_point = _v_add(position, _v_scale(forward, distance))

    # Rotation: the model turns by +angle, so the camera orbits by -angle.
    camera_turn = _camera_turn(orientation, rx * dt, ry * dt, rz * dt)
    offset = _q_rotate(camera_turn, _v_sub(position, focal_point))
    orientation = _q_normalize(_q_mul(camera_turn, orientation))
    position = _v_add(focal_point, offset)

    # Pan: the model moves by +v visible heights, so the camera moves by -v.
    right = _q_rotate(orientation, (1.0, 0.0, 0.0))
    up = _q_rotate(orientation, (0.0, 1.0, 0.0))
    visible = _visible_height(pose, distance)
    shift = _v_add(_v_scale(right, -vx * visible * dt), _v_scale(up, -vy * visible * dt))
    position = _v_add(position, shift)
    focal_point = _v_add(focal_point, shift)

    # Zoom: positive z brings the model closer.
    factor = math.exp(-vz * dt)
    height = pose.get("height")
    if pose.get("ortho"):
        if height is not None:
            height = max(float(height) * factor, MIN_FOCAL_DISTANCE)
    else:
        distance = max(distance * factor, MIN_FOCAL_DISTANCE)
        forward = _q_rotate(orientation, (0.0, 0.0, -1.0))
        position = _v_sub(focal_point, _v_scale(forward, distance))

    return {
        "position": position,
        "orientation": orientation,
        "focal_distance": distance,
        "ortho": pose.get("ortho", False),
        "height": height,
        "height_angle": pose.get("height_angle"),
    }


def _camera_turn(orientation, pitch_deg, yaw_deg, roll_deg):
    """Quaternion that orbits the camera for a model turn of (pitch, yaw, roll) degrees."""
    right = _q_rotate(orientation, (1.0, 0.0, 0.0))
    out = _q_rotate(orientation, (0.0, 0.0, 1.0))
    if not TURNTABLE:
        # One rotation about the combined axis: the three speeds act at once.
        up = _q_rotate(orientation, (0.0, 1.0, 0.0))
        axis = _v_add(_v_add(_v_scale(right, pitch_deg), _v_scale(up, yaw_deg)), _v_scale(out, roll_deg))
        angle = _v_length(axis)
        if angle <= ZERO_EPSILON:
            return _Q_IDENTITY
        return _q_from_axis_angle(axis, -angle)


    roll = _q_from_axis_angle(out, -roll_deg)
    pitch = _q_from_axis_angle(right, -pitch_deg)
    if _crosses_pole(orientation, pitch):
        pitch = _Q_IDENTITY
    yaw = _q_from_axis_angle(WORLD_UP, -yaw_deg)
    return _q_mul(yaw, _q_mul(pitch, roll))


def _crosses_pole(orientation, pitch):
    """True if the pitch would bring the view direction closer than the margin to world up/down."""
    limit = math.cos(math.radians(POLE_MARGIN_DEGREES))
    forward_before = _q_rotate(orientation, (0.0, 0.0, -1.0))
    forward_after = _q_rotate(_q_mul(pitch, orientation), (0.0, 0.0, -1.0))
    before = _v_dot(forward_before, WORLD_UP)
    after = _v_dot(forward_after, WORLD_UP)
    # Going over the pole flips the horizontal part of the view direction.
    horizontal_before = _v_sub(forward_before, _v_scale(WORLD_UP, before))
    horizontal_after = _v_sub(forward_after, _v_scale(WORLD_UP, after))
    if _v_dot(horizontal_before, horizontal_after) < 0.0:
        return True
    # Within the margin, only moving away from the pole is allowed.
    return abs(after) > limit and abs(after) > abs(before)


def _view_command_pose(pose, name):
    """The pose a view command turns to: a standard view, or the level horizon."""
    if name == "level":
        forward = _q_rotate(pose["orientation"], (0.0, 0.0, -1.0))
        up = _q_rotate(pose["orientation"], (0.0, 1.0, 0.0))
        return _oriented_pose(pose, forward, _level_up(forward, up))
    forward, up = STANDARD_VIEWS[name]
    return _oriented_pose(pose, forward, up)


def _snap_directions():
    """(name, direction) for every view a stream can snap to."""
    out = [(name, view[0]) for name, view in STANDARD_VIEWS.items() if name != "isometric"]
    s = 1.0 / math.sqrt(3.0)
    for x in (-s, s):
        for y in (-s, s):
            for z in (-s, s):
                out.append(("isometric", (x, y, z)))
    return out


_SNAP_DIRECTIONS = _snap_directions()


def _snap_candidate(pose, cone_degrees):
    """The name of the snap view whose cone holds the view direction, or None."""
    direction = _nearest_snap_direction(pose, cone_degrees)
    return direction[0] if direction else None


def _nearest_snap_direction(pose, cone_degrees):
    forward = _q_rotate(pose["orientation"], (0.0, 0.0, -1.0))
    limit = math.cos(math.radians(cone_degrees))
    best = None
    for name, direction in _SNAP_DIRECTIONS:
        d = _v_dot(forward, direction)
        if d >= limit and (best is None or d > best[2]):
            best = (name, direction, d)
    return best


def _snapped_pose(pose):
    """The pose exactly on the nearest snap view, up on the nearest world axis; None outside every cone."""
    found = _nearest_snap_direction(pose, SNAP_CONE_DEGREES)
    if found is None:
        return None
    forward = found[1]
    up = _nearest_axis_up(forward, _q_rotate(pose["orientation"], (0.0, 1.0, 0.0)))
    return _oriented_pose(pose, forward, up)


_WORLD_AXES = (
    (1.0, 0.0, 0.0), (-1.0, 0.0, 0.0),
    (0.0, 1.0, 0.0), (0.0, -1.0, 0.0),
    (0.0, 0.0, 1.0), (0.0, 0.0, -1.0),
)


def _nearest_axis_up(forward, up):
    """The world axis, made perpendicular to forward, that lies closest to the current up."""
    best, best_dot = None, -2.0
    for axis in _WORLD_AXES:
        projected = _v_sub(axis, _v_scale(forward, _v_dot(axis, forward)))
        if _v_length(projected) < 1e-6:
            continue
        projected = _v_normalize(projected)
        d = _v_dot(projected, up)
        if d > best_dot:
            best, best_dot = projected, d
    return best


def _level_up(forward, up):
    """Screen up for a level horizon: world up made perpendicular to the view."""
    projected = _v_sub(WORLD_UP, _v_scale(forward, _v_dot(WORLD_UP, forward)))
    if _v_length(projected) < 1e-3:
        # Looking straight up or down: there is no horizon; square it to an axis.
        return _nearest_axis_up(forward, up)
    return _v_normalize(projected)


def _oriented_pose(pose, forward, up):
    """The pose turned about its focal point to look along forward with up, at the same distance and zoom."""
    distance = max(float(pose["focal_distance"]), MIN_FOCAL_DISTANCE)
    old_forward = _q_rotate(pose["orientation"], (0.0, 0.0, -1.0))
    focal_point = _v_add(pose["position"], _v_scale(old_forward, distance))
    forward = _v_normalize(forward)
    up = _v_normalize(_v_sub(up, _v_scale(forward, _v_dot(up, forward))))
    right = _v_cross(forward, up)
    new = dict(pose)
    new["orientation"] = _q_from_basis(right, up, _v_scale(forward, -1.0))
    new["position"] = _v_sub(focal_point, _v_scale(forward, distance))
    new["focal_distance"] = distance
    return new


def _q_from_basis(x, y, z):
    """Quaternion whose rotation maps the local X, Y, Z axes onto x, y, z (orthonormal, right-handed)."""
    m00, m01, m02 = x[0], y[0], z[0]
    m10, m11, m12 = x[1], y[1], z[1]
    m20, m21, m22 = x[2], y[2], z[2]
    trace = m00 + m11 + m22
    if trace > 0.0:
        s = math.sqrt(trace + 1.0) * 2.0
        q = ((m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, 0.25 * s)
    elif m00 > m11 and m00 > m22:
        s = math.sqrt(1.0 + m00 - m11 - m22) * 2.0
        q = (0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s)
    elif m11 > m22:
        s = math.sqrt(1.0 + m11 - m00 - m22) * 2.0
        q = ((m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s)
    else:
        s = math.sqrt(1.0 + m22 - m00 - m11) * 2.0
        q = ((m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s)
    return _q_normalize(q)


def _q_slerp(a, b, t):
    d = sum(a[i] * b[i] for i in range(4))
    if d < 0.0:
        b, d = tuple(-c for c in b), -d
    if d > 0.9995:
        return _q_normalize(tuple(a[i] + (b[i] - a[i]) * t for i in range(4)))
    theta = math.acos(_clamp(d, -1.0, 1.0))
    sa = math.sin((1.0 - t) * theta) / math.sin(theta)
    sb = math.sin(t * theta) / math.sin(theta)
    return tuple(a[i] * sa + b[i] * sb for i in range(4))


def _interpolate_pose(start, target, t):
    """A pose part of the way from start to target, turning about the shared focal point."""
    if t >= 1.0:
        return target
    distance = float(start["focal_distance"])
    forward = _q_rotate(start["orientation"], (0.0, 0.0, -1.0))
    focal_point = _v_add(start["position"], _v_scale(forward, distance))
    orientation = _q_slerp(start["orientation"], target["orientation"], t)
    forward = _q_rotate(orientation, (0.0, 0.0, -1.0))
    new = dict(start)
    new["orientation"] = orientation
    new["position"] = _v_sub(focal_point, _v_scale(forward, distance))
    return new


def _ease(t):
    """Ease-out: fast start, gentle arrival."""
    t = _clamp(t, 0.0, 1.0)
    return 1.0 - (1.0 - t) ** 3


def _feedback_datagram(event, view):
    return json.dumps(
        {"magic": "GYROGLIDE", "version": PROTOCOL_VERSION, "type": "feedback", "event": event, "view": view},
        separators=(",", ":"),
    ).encode("utf-8")


def _visible_height(pose, distance):
    if pose.get("ortho"):
        height = pose.get("height")
        return float(height) if height else distance
    angle = pose.get("height_angle")
    if not angle:
        angle = math.radians(45.0)
    return 2.0 * distance * math.tan(float(angle) / 2.0)


_Q_IDENTITY = (0.0, 0.0, 0.0, 1.0)


def _q_from_axis_angle(axis, degrees):
    axis = _v_normalize(axis)
    half = math.radians(degrees) / 2.0
    s = math.sin(half)
    return (axis[0] * s, axis[1] * s, axis[2] * s, math.cos(half))


def _q_mul(a, b):
    """Hamilton product a*b: rotates by b, then by a."""
    ax, ay, az, aw = a
    bx, by, bz, bw = b
    return (
        aw * bx + ax * bw + ay * bz - az * by,
        aw * by - ax * bz + ay * bw + az * bx,
        aw * bz + ax * by - ay * bx + az * bw,
        aw * bw - ax * bx - ay * by - az * bz,
    )


def _q_rotate(q, v):
    x, y, z, w = q
    # v' = v + 2w(u × v) + 2u × (u × v), u = (x, y, z)
    u = (x, y, z)
    uv = _v_cross(u, v)
    uuv = _v_cross(u, uv)
    return (
        v[0] + 2.0 * (w * uv[0] + uuv[0]),
        v[1] + 2.0 * (w * uv[1] + uuv[1]),
        v[2] + 2.0 * (w * uv[2] + uuv[2]),
    )


def _q_normalize(q):
    n = math.sqrt(sum(c * c for c in q))
    if n <= ZERO_EPSILON:
        return _Q_IDENTITY
    return tuple(c / n for c in q)


def _v_add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def _v_sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def _v_scale(v, s):
    return (v[0] * s, v[1] * s, v[2] * s)


def _v_dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def _v_cross(a, b):
    return (
        a[1] * b[2] - a[2] * b[1],
        a[2] * b[0] - a[0] * b[2],
        a[0] * b[1] - a[1] * b[0],
    )


def _v_length(v):
    return math.sqrt(_v_dot(v, v))


def _v_normalize(v):
    n = _v_length(v)
    if n <= ZERO_EPSILON:
        return v
    return (v[0] / n, v[1] / n, v[2] / n)


# ---------------------------------------------------------------------------
# FreeCAD / Coin access (GUI thread only)
# ---------------------------------------------------------------------------


def _freecad_gui_ready():
    if FreeCADGui is None:
        return False
    try:
        return _get_active_view() is not None and _get_camera() is not None
    except Exception:
        return False


def _get_active_view():
    if FreeCADGui is None:
        return None

    try:
        doc = FreeCADGui.ActiveDocument
        if doc is not None and hasattr(doc, "ActiveView"):
            return doc.ActiveView
    except Exception:
        pass

    try:
        return FreeCADGui.activeDocument().activeView()
    except Exception:
        return None


def _get_camera():
    view = _get_active_view()
    if view is None:
        return None

    try:
        return view.getCameraNode()
    except Exception:
        pass

    return None


def _fit_all():
    try:
        view = _get_active_view()
        if view is not None:
            view.fitAll()
            _log("Fit all")
    except Exception as exc:
        _log("Could not fit all: %s" % exc)


def _redraw():
    try:
        view = _get_active_view()
        if view is not None:
            view.redraw()
    except Exception:
        pass


def _read_camera_pose(cam):
    position = _vec_tuple(cam.position.getValue())
    orientation = _q_normalize(tuple(float(c) for c in cam.orientation.getValue().getValue()))

    focal_distance = _safe_get_field(cam, "focalDistance")
    if focal_distance is None or float(focal_distance) <= ZERO_EPSILON:
        focal_distance = FALLBACK_FOCAL_DISTANCE

    height_angle = _safe_get_field(cam, "heightAngle")
    height = None
    ortho = False
    if height_angle is None:
        height = _safe_get_field(cam, "height")
        ortho = height is not None

    return {
        "position": position,
        "orientation": orientation,
        "focal_distance": float(focal_distance),
        "ortho": ortho,
        "height": height,
        "height_angle": height_angle,
    }


def _write_camera_pose(cam, pose):
    x, y, z = pose["position"]
    cam.position.setValue(x, y, z)

    qx, qy, qz, qw = pose["orientation"]
    try:
        cam.orientation.setValue(qx, qy, qz, qw)
    except Exception:
        cam.orientation.setValue(coin.SbRotation(qx, qy, qz, qw))

    if hasattr(cam, "focalDistance"):
        try:
            cam.focalDistance.setValue(float(pose["focal_distance"]))
        except Exception:
            pass

    if pose.get("ortho") and pose.get("height") is not None and hasattr(cam, "height"):
        try:
            cam.height.setValue(float(pose["height"]))
        except Exception:
            pass


def _vec_tuple(v):
    try:
        return float(v[0]), float(v[1]), float(v[2])
    except Exception:
        pass

    try:
        g = v.getValue()
        return float(g[0]), float(g[1]), float(g[2])
    except Exception:
        pass

    return float(v.x), float(v.y), float(v.z)


def _safe_get_field(obj, name):
    try:
        field = getattr(obj, name)
    except Exception:
        return None

    try:
        return field.getValue()
    except Exception:
        return None


def _clamp(x, lo, hi):
    return max(lo, min(hi, float(x)))


def _timestamp():
    try:
        return time.strftime("%Y-%m-%d %H:%M:%S")
    except Exception:
        return str(time.time())


def _log(text):
    if not LOG_TO_FILE:
        return

    try:
        with open(LOG_PATH, "a", encoding="utf-8") as f:
            for line in str(text).splitlines() or [""]:
                f.write("[%s] %s\n" % (_timestamp(), line))
    except Exception:
        pass


def _msg(text):
    line = str(text)
    if FreeCAD is not None:
        try:
            FreeCAD.Console.PrintMessage(line + "\n")
            return
        except Exception:
            pass
    print(line)


def _err(text):
    line = str(text)
    if FreeCAD is not None:
        try:
            FreeCAD.Console.PrintError(line + "\n")
            return
        except Exception:
            pass
    print(line)


if _ctl is None:
    _ctl = GyroglideController()

if FreeCAD is not None:
    _msg(
        "gyroglide_freecad loaded (protocol v%s): frames are speeds applied to the "
        "current view%s. Log: %s. Use status(), debug(), tail_log()."
        % (PROTOCOL_VERSION, ", turntable" if TURNTABLE else ", free rotation", LOG_PATH)
    )
_log("Module loaded")
