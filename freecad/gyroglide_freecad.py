"""
gyroglide_freecad.py

Gyroglide FreeCAD macro module.

Behavior:
- Current FreeCAD camera/view is zero when streaming starts.
- First iPhone packet becomes the phone baseline, so the camera does not jump.
- Later packets are applied as deltas from that baseline.
- The camera orbits the cached focal point and always points at it.
- If streaming stops, the last useful applied camera pose is committed as the new neutral.
- Final zero/reset packets are debounced so stopping the stream does not flicker back to start.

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
    recache()
    commit()
    status()
    debug()
    tail_log()
    clear_log()
    send_test_packet(rx=20, ry=10, rz=0)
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

ANGLE_SCALE = 1.0
TRANSLATION_SCALE = 1.0

MAX_ABS_DEGREES = 1000000.0
MAX_ABS_TRANSLATION = 1000000.0

GUI_TIMER_INTERVAL_MS = 16

HEARTBEAT_SECONDS = 3.0
STALE_PACKET_SECONDS = 1.0
STALE_COMMIT_SECONDS = 0.75

# Important:
# If the stream stops and the app sends one/few final zero packets, applying
# those immediately causes the flicker you described. This debounce means:
# - a brief zero burst is ignored, preserving the last useful pose
# - a deliberate return-to-zero still works if it remains zero long enough
ZERO_RETURN_CONFIRM_SECONDS = 0.35

LOG_TO_FILE = True
LOG_EVERY_PACKET = False
LOG_EVERY_APPLY = False

EULER_ORDER = "ZYX"

# Current direction tuning from your tests.
INVERT_RX = True
INVERT_RY = True
INVERT_RZ = False

# x/y/z are focal-point translation values.
INVERT_X = True
INVERT_Y = True
INVERT_Z = True

ALLOW_ROLL = True
USE_PLUGIN_UNWRAP = True

FALLBACK_FOCAL_DISTANCE = 100.0
ZERO_EPSILON = 1e-9

COMMITTABLE_ROTATION_EPSILON_DEG = 0.01
COMMITTABLE_TRANSLATION_EPSILON = 0.000001

_ctl = None


def _module_dir():
    try:
        return os.path.dirname(os.path.abspath(__file__))
    except Exception:
        return os.getcwd()


LOG_PATH = os.path.join(_module_dir(), "gyroglide_freecad.log")


class GyroglideController:
    def __init__(self):
        self.running = False
        self.host = DEFAULT_HOST
        self.port = DEFAULT_PORT

        self._sock = None
        self._thread = None
        self._timer = None
        self._lock = threading.RLock()

        self._last_packet = None
        self._last_packet_at = None

        self._last_rotation = (0.0, 0.0, 0.0)
        self._last_wrapped_rotation = (0.0, 0.0, 0.0)
        self._last_unwrapped_absolute_rotation = (0.0, 0.0, 0.0)
        self._last_unwrapped_relative_rotation = (0.0, 0.0, 0.0)
        self._last_translation = (0.0, 0.0, 0.0)
        self._last_raw_translation = (0.0, 0.0, 0.0)
        self._last_relative_translation = (0.0, 0.0, 0.0)

        self._last_error = None
        self._last_apply_error = None
        self._last_udp_error = None
        self._last_heartbeat_at = 0.0

        self._packets_received = 0
        self._packets_parsed = 0
        self._packets_bad = 0
        self._applies_attempted = 0
        self._applies_ok = 0
        self._applies_failed = 0
        self._udp_errors = 0
        self._timer_ticks = 0
        self._commits = 0
        self._ignored_zero_packets = 0

        self._started_at = None
        self._neutral = None

        self._pending_motion = None
        self._pending_seq = 0
        self._applied_seq = 0

        self._unwrap_initialized = False
        self._prev_wrapped_rotation = (0.0, 0.0, 0.0)
        self._continuous_absolute_rotation = (0.0, 0.0, 0.0)
        self._baseline_continuous_rotation = (0.0, 0.0, 0.0)
        self._baseline_translation = (0.0, 0.0, 0.0)

        self._stream_active = False
        self._committed_after_stale = False

        self._last_committable_camera = None
        self._last_committable_at = None
        self._last_committable_motion = None

        self._zero_return_started_at = None

    def start(self, host=DEFAULT_HOST, port=DEFAULT_PORT):
        with self._lock:
            if self.running:
                _msg("Gyroglide already running on %s:%s" % (self.host, self.port))
                return True

            self.host = host
            self.port = int(port)
            self._reset_runtime_counters()
            self._reset_phone_baseline()
            self._stream_active = False
            self._committed_after_stale = False
            self._last_committable_camera = None
            self._last_committable_at = None
            self._last_committable_motion = None
            self._zero_return_started_at = None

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

            if not self.recache(reset_phone_baseline=True):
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

    def _reset_runtime_counters(self):
        self._last_error = None
        self._last_apply_error = None
        self._last_udp_error = None
        self._packets_received = 0
        self._packets_parsed = 0
        self._packets_bad = 0
        self._applies_attempted = 0
        self._applies_ok = 0
        self._applies_failed = 0
        self._udp_errors = 0
        self._timer_ticks = 0
        self._commits = 0
        self._ignored_zero_packets = 0
        self._pending_motion = None
        self._pending_seq = 0
        self._applied_seq = 0
        self._last_packet_at = None
        self._last_heartbeat_at = time.time()
        self._started_at = time.time()

    def stop(self):
        with self._lock:
            if not self.running:
                _msg("Gyroglide already stopped")
                return True

            _log("=== Gyroglide stop requested ===")

            try:
                self._commit_saved_or_current_camera_as_neutral(reason="stop")
            except Exception:
                _log("Commit on stop failed:\n%s" % traceback.format_exc())

            self.running = False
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

    def recache(self, reset_phone_baseline=True):
        try:
            ok = self._cache_current_camera_as_neutral()
            if ok and reset_phone_baseline:
                self._reset_phone_baseline()
                self._stream_active = False
                self._committed_after_stale = False
                self._last_committable_camera = None
                self._last_committable_at = None
                self._last_committable_motion = None
                self._zero_return_started_at = None
            return ok
        except Exception as exc:
            self._last_error = "Could not recache camera: %s" % exc
            _err(self._last_error)
            _err(traceback.format_exc())
            _log(self._last_error)
            _log(traceback.format_exc())
            return False

    def _cache_current_camera_as_neutral(self):
        cam = _get_camera()
        if cam is None:
            self._last_error = "No active camera found."
            _err(self._last_error)
            _log(self._last_error)
            return False

        snap = _snapshot_camera(cam)
        if snap is None:
            self._last_error = "Could not snapshot active camera."
            _err(self._last_error)
            _log(self._last_error)
            return False

        self._neutral = _neutral_from_snapshot(snap)
        if self._neutral is None:
            self._last_error = "Could not derive neutral orbit from camera snapshot."
            _err(self._last_error)
            _log(self._last_error)
            return False

        message = (
            "Gyroglide cached current camera as neutral. Focal point %s, orbit distance %.6f, focalDistance %.6f"
            % (
                _fmt_vec(self._neutral["focal_point"]),
                self._neutral["orbit_distance"],
                self._neutral["focal_distance"],
            )
        )
        _msg(message)
        _log(message)
        return True

    def _commit_saved_or_current_camera_as_neutral(self, reason="stale"):
        snap = self._last_committable_camera
        source = "last_committable_camera"

        if snap is None:
            cam = _get_camera()
            if cam is None:
                _log("Commit skipped: no camera available")
                return False
            snap = _snapshot_camera(cam)
            source = "current_camera"

        if snap is None:
            _log("Commit skipped: could not snapshot camera")
            return False

        neutral = _neutral_from_snapshot(snap)
        if neutral is None:
            _log("Commit skipped: could not derive neutral from snapshot")
            return False

        self._neutral = neutral
        self._reset_phone_baseline()
        self._stream_active = False
        self._committed_after_stale = True
        self._pending_motion = None
        self._pending_seq = self._applied_seq
        self._zero_return_started_at = None
        self._commits += 1

        try:
            cam = _get_camera()
            if cam is not None:
                _apply_camera_snapshot(cam, snap)
                _redraw()
        except Exception:
            _log("Could not restore committed snapshot to camera:\n%s" % traceback.format_exc())

        message = (
            "Gyroglide committed camera pose as new neutral. "
            "reason=%s source=%s commits=%s focal=%s distance=%.6f motion=%s"
            % (
                reason,
                source,
                self._commits,
                _fmt_vec(self._neutral["focal_point"]),
                self._neutral["orbit_distance"],
                self._last_committable_motion,
            )
        )
        _msg(message)
        _log(message)
        return True

    def status(self):
        s = self._status_dict()
        _msg("Gyroglide status: %s" % s)
        _log("Status requested: %s" % s)
        return s

    def debug(self):
        s = self._status_dict()
        lines = [
            "Gyroglide debug",
            "  running: %s" % s["running"],
            "  udp: %s:%s" % (s["host"], s["port"]),
            "  log_path: %s" % LOG_PATH,
            "  packets_received: %s" % s["packets_received"],
            "  packets_parsed: %s" % s["packets_parsed"],
            "  packets_bad: %s" % s["packets_bad"],
            "  pending_seq: %s" % s["pending_seq"],
            "  applied_seq: %s" % s["applied_seq"],
            "  timer_ticks: %s" % s["timer_ticks"],
            "  applies_attempted: %s" % s["applies_attempted"],
            "  applies_ok: %s" % s["applies_ok"],
            "  applies_failed: %s" % s["applies_failed"],
            "  commits: %s" % s["commits"],
            "  ignored_zero_packets: %s" % s["ignored_zero_packets"],
            "  zero_return_started_at: %s" % s["zero_return_started_at"],
            "  stream_active: %s" % s["stream_active"],
            "  committed_after_stale: %s" % s["committed_after_stale"],
            "  has_committable_camera: %s" % s["has_committable_camera"],
            "  last_committable_motion: %s" % (s["last_committable_motion"],),
            "  stale_packets: %s" % s["stale_packets"],
            "  seconds_since_last_packet: %s" % s["seconds_since_last_packet"],
            "  last_rotation_applied: %s" % (s["last_rotation_applied"],),
            "  last_rotation_wrapped_raw: %s" % (s["last_rotation_wrapped_raw"],),
            "  last_rotation_unwrapped_absolute: %s" % (s["last_rotation_unwrapped_absolute"],),
            "  last_rotation_unwrapped_relative: %s" % (s["last_rotation_unwrapped_relative"],),
            "  baseline_rotation: %s" % (s["baseline_rotation"],),
            "  last_raw_translation: %s" % (s["last_raw_translation"],),
            "  last_relative_translation: %s" % (s["last_relative_translation"],),
            "  baseline_translation: %s" % (s["baseline_translation"],),
            "  last_translation_applied: %s" % (s["last_translation_applied"],),
            "  last_error: %s" % s["last_error"],
            "  last_udp_error: %s" % s["last_udp_error"],
            "  last_apply_error: %s" % s["last_apply_error"],
            "  invert_rotation: %s" % (s["invert_rotation"],),
            "  use_plugin_unwrap: %s" % s["use_plugin_unwrap"],
        ]
        if self._neutral is not None:
            lines.extend([
                "  focal_point: %s" % (s.get("focal_point"),),
                "  orbit_distance: %s" % s.get("orbit_distance"),
                "  focal_distance: %s" % s.get("focal_distance"),
            ])
        text = "\n".join(lines)
        _msg(text)
        _log(text)
        return s

    def _status_dict(self):
        now = time.time()
        uptime = None
        if self._started_at:
            uptime = max(0.0, now - self._started_at)

        seconds_since_last_packet = None
        stale = None
        if self._last_packet_at is not None:
            seconds_since_last_packet = max(0.0, now - self._last_packet_at)
            stale = seconds_since_last_packet > STALE_PACKET_SECONDS
        elif self.running:
            stale = True

        s = {
            "running": self.running,
            "host": self.host,
            "port": self.port,
            "log_path": LOG_PATH,
            "packets_received": self._packets_received,
            "packets_parsed": self._packets_parsed,
            "packets_bad": self._packets_bad,
            "udp_errors": self._udp_errors,
            "timer_ticks": self._timer_ticks,
            "pending_seq": self._pending_seq,
            "applied_seq": self._applied_seq,
            "pending_unapplied": self._pending_seq - self._applied_seq,
            "applies_attempted": self._applies_attempted,
            "applies_ok": self._applies_ok,
            "applies_failed": self._applies_failed,
            "commits": self._commits,
            "ignored_zero_packets": self._ignored_zero_packets,
            "zero_return_started_at": self._zero_return_started_at,
            "stream_active": self._stream_active,
            "committed_after_stale": self._committed_after_stale,
            "has_committable_camera": self._last_committable_camera is not None,
            "last_committable_motion": self._last_committable_motion,
            "last_committable_at": self._last_committable_at,
            "last_rotation_applied": self._last_rotation,
            "last_rotation_wrapped_raw": self._last_wrapped_rotation,
            "last_rotation_unwrapped_absolute": self._last_unwrapped_absolute_rotation,
            "last_rotation_unwrapped_relative": self._last_unwrapped_relative_rotation,
            "baseline_rotation": self._baseline_continuous_rotation,
            "last_raw_translation": self._last_raw_translation,
            "last_relative_translation": self._last_relative_translation,
            "baseline_translation": self._baseline_translation,
            "last_translation_applied": self._last_translation,
            "last_packet": self._last_packet,
            "last_error": self._last_error,
            "last_udp_error": self._last_udp_error,
            "last_apply_error": self._last_apply_error,
            "last_packet_at": self._last_packet_at,
            "seconds_since_last_packet": seconds_since_last_packet,
            "stale_packets": stale,
            "uptime_seconds": uptime,
            "has_neutral_camera": self._neutral is not None,
            "unwrap_initialized": self._unwrap_initialized,
            "invert_rotation": (INVERT_RX, INVERT_RY, INVERT_RZ),
            "invert_translation": (INVERT_X, INVERT_Y, INVERT_Z),
            "use_plugin_unwrap": USE_PLUGIN_UNWRAP,
            "gui_timer_active": self._timer is not None,
            "qt_available": QtCore is not None,
        }

        if self._neutral is not None:
            s["focal_point"] = _vec_tuple(self._neutral["focal_point"])
            s["orbit_distance"] = self._neutral["orbit_distance"]
            s["focal_distance"] = self._neutral["focal_distance"]

        return s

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

        with self._lock:
            pending = self._pending_motion
            pending_seq = self._pending_seq

        if pending is not None and pending_seq != self._applied_seq:
            rx, ry, rz, x, y, z = pending
            ok = self._apply_motion(rx, ry, rz, x, y, z, seq=pending_seq)
            if ok:
                self._applied_seq = pending_seq

        now = time.time()
        if (
            self._stream_active
            and not self._committed_after_stale
            and self._last_packet_at is not None
            and now - self._last_packet_at >= STALE_COMMIT_SECONDS
        ):
            self._commit_saved_or_current_camera_as_neutral(reason="stale_packets")
            return

    def _reset_phone_baseline(self):
        self._unwrap_initialized = False
        self._prev_wrapped_rotation = (0.0, 0.0, 0.0)
        self._continuous_absolute_rotation = (0.0, 0.0, 0.0)
        self._baseline_continuous_rotation = (0.0, 0.0, 0.0)
        self._baseline_translation = (0.0, 0.0, 0.0)
        self._last_unwrapped_absolute_rotation = (0.0, 0.0, 0.0)
        self._last_unwrapped_relative_rotation = (0.0, 0.0, 0.0)
        self._last_relative_translation = (0.0, 0.0, 0.0)

    def _motion_relative_to_baseline(self, raw_rx, raw_ry, raw_rz, raw_x, raw_y, raw_z):
        wrapped = (float(raw_rx), float(raw_ry), float(raw_rz))
        raw_translation = (float(raw_x), float(raw_y), float(raw_z))

        if not USE_PLUGIN_UNWRAP:
            absolute = wrapped
        elif not self._unwrap_initialized:
            absolute = wrapped
        else:
            prev_wrapped = self._prev_wrapped_rotation
            prev_abs = self._continuous_absolute_rotation
            absolute = (
                _unwrap_one(prev_wrapped[0], prev_abs[0], wrapped[0]),
                _unwrap_one(prev_wrapped[1], prev_abs[1], wrapped[1]),
                _unwrap_one(prev_wrapped[2], prev_abs[2], wrapped[2]),
            )

        if not self._unwrap_initialized:
            self._unwrap_initialized = True
            self._baseline_continuous_rotation = absolute
            self._baseline_translation = raw_translation
            _log(
                "Phone baseline initialized. rotation=%s translation=%s"
                % (self._baseline_continuous_rotation, self._baseline_translation)
            )

        self._prev_wrapped_rotation = wrapped
        self._continuous_absolute_rotation = absolute

        relative_rotation = (
            absolute[0] - self._baseline_continuous_rotation[0],
            absolute[1] - self._baseline_continuous_rotation[1],
            absolute[2] - self._baseline_continuous_rotation[2],
        )

        relative_translation = (
            raw_translation[0] - self._baseline_translation[0],
            raw_translation[1] - self._baseline_translation[1],
            raw_translation[2] - self._baseline_translation[2],
        )

        self._last_unwrapped_absolute_rotation = absolute
        self._last_unwrapped_relative_rotation = relative_rotation
        self._last_raw_translation = raw_translation
        self._last_relative_translation = relative_translation

        return (
            relative_rotation[0],
            relative_rotation[1],
            relative_rotation[2],
            relative_translation[0],
            relative_translation[1],
            relative_translation[2],
        )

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
                self._last_packet_at = time.time()
                self._stream_active = True
                self._committed_after_stale = False

                packet_text = data.decode("utf-8", "replace").strip()
                motion = _parse_packet(packet_text)

                if motion is None:
                    self._packets_bad += 1
                    self._last_error = "Ignored unparsable packet: %r" % packet_text
                    if self._packets_bad <= 5 or self._packets_bad % 50 == 0:
                        _err(self._last_error)
                        _log(self._last_error)
                    continue

                self._packets_parsed += 1

                raw_rx, raw_ry, raw_rz, raw_x, raw_y, raw_z = motion

                rx, ry, rz, x, y, z = self._motion_relative_to_baseline(
                    raw_rx,
                    raw_ry,
                    raw_rz,
                    raw_x,
                    raw_y,
                    raw_z,
                )

                if INVERT_RX:
                    rx = -rx
                if INVERT_RY:
                    ry = -ry
                if INVERT_RZ:
                    rz = -rz

                if INVERT_X:
                    x = -x
                if INVERT_Y:
                    y = -y
                if INVERT_Z:
                    z = -z

                rx = _clamp(rx * ANGLE_SCALE, -MAX_ABS_DEGREES, MAX_ABS_DEGREES)
                ry = _clamp(ry * ANGLE_SCALE, -MAX_ABS_DEGREES, MAX_ABS_DEGREES)
                rz = _clamp(rz * ANGLE_SCALE, -MAX_ABS_DEGREES, MAX_ABS_DEGREES)

                x = _clamp(x * TRANSLATION_SCALE, -MAX_ABS_TRANSLATION, MAX_ABS_TRANSLATION)
                y = _clamp(y * TRANSLATION_SCALE, -MAX_ABS_TRANSLATION, MAX_ABS_TRANSLATION)
                z = _clamp(z * TRANSLATION_SCALE, -MAX_ABS_TRANSLATION, MAX_ABS_TRANSLATION)

                is_zero_motion = _is_zero_motion(rx, ry, rz, x, y, z)

                # Anti-flicker fix:
                # If we already have a useful pose and the app suddenly sends
                # zero packets, do not apply them immediately. This avoids the
                # stop-stream flicker: zero -> stale commit -> restored pose.
                if is_zero_motion and self._last_committable_camera is not None:
                    now = time.time()
                    if self._zero_return_started_at is None:
                        self._zero_return_started_at = now

                    elapsed = now - self._zero_return_started_at

                    if elapsed < ZERO_RETURN_CONFIRM_SECONDS:
                        self._ignored_zero_packets += 1
                        with self._lock:
                            self._last_packet = packet_text
                            self._last_wrapped_rotation = (raw_rx, raw_ry, raw_rz)
                            self._last_rotation = (rx, ry, rz)
                            self._last_translation = (x, y, z)
                        if LOG_EVERY_PACKET:
                            _log(
                                "Ignored debounced zero packet elapsed=%.3f text=%r"
                                % (elapsed, packet_text)
                            )
                        continue

                    # If zero stayed long enough, treat it as intentional.
                    self._last_committable_camera = None
                    self._last_committable_at = None
                    self._last_committable_motion = None
                else:
                    self._zero_return_started_at = None

                with self._lock:
                    self._last_packet = packet_text
                    self._last_wrapped_rotation = (raw_rx, raw_ry, raw_rz)
                    self._last_rotation = (rx, ry, rz)
                    self._last_translation = (x, y, z)
                    self._pending_motion = (rx, ry, rz, x, y, z)
                    self._pending_seq += 1

                if LOG_EVERY_PACKET:
                    _log(
                        "Packet seq=%s raw_rot=%s rel_rot=%s applied_rot=%s raw_xyz=%s rel_xyz=%s applied_xyz=%s zero=%s text=%r"
                        % (
                            self._pending_seq,
                            (raw_rx, raw_ry, raw_rz),
                            self._last_unwrapped_relative_rotation,
                            (rx, ry, rz),
                            (raw_x, raw_y, raw_z),
                            self._last_relative_translation,
                            (x, y, z),
                            is_zero_motion,
                            packet_text,
                        )
                    )

            except Exception as exc:
                self._udp_errors += 1
                self._last_udp_error = "UDP loop error: %s" % exc
                self._last_error = self._last_udp_error
                _err(self._last_udp_error)
                _err(traceback.format_exc())
                _log(self._last_udp_error)
                _log(traceback.format_exc())
                time.sleep(0.05)

        _log("UDP thread exited")

    def _apply_motion(self, rx, ry, rz, x, y, z, seq=None):
        self._applies_attempted += 1

        if not self.running:
            return False

        if self._neutral is None:
            self._applies_failed += 1
            self._last_apply_error = "No neutral camera cached."
            _log(self._last_apply_error)
            return False

        try:
            cam = _get_camera()
            if cam is None:
                self._applies_failed += 1
                self._last_apply_error = "No active camera found while applying motion."
                self._last_error = self._last_apply_error
                _err(self._last_apply_error)
                _log(self._last_apply_error)
                return False

            neutral_position = self._neutral["position"]
            neutral_rotation = self._neutral["rotation"]
            neutral_focal_point = self._neutral["focal_point"]
            neutral_offset = self._neutral["offset"]
            neutral_up = self._neutral["up"]
            neutral_focal_distance = float(self._neutral["focal_distance"])
            neutral_orbit_distance = float(self._neutral["orbit_distance"])

            is_zero_rotation = (
                abs(rx) <= ZERO_EPSILON
                and abs(ry) <= ZERO_EPSILON
                and abs(rz) <= ZERO_EPSILON
            )
            is_zero_translation = (
                abs(x) <= ZERO_EPSILON
                and abs(y) <= ZERO_EPSILON
                and abs(z) <= ZERO_EPSILON
            )

            if is_zero_rotation and is_zero_translation:
                cam.position.setValue(neutral_position)
                cam.orientation.setValue(neutral_rotation)
                _set_camera_distance_fields(
                    cam,
                    focal_distance=neutral_focal_distance,
                    height_angle=self._neutral.get("height_angle"),
                )
                _redraw()
                self._applies_ok += 1
                self._last_apply_error = None
                if LOG_EVERY_APPLY:
                    _log("Apply ok seq=%s zero restore" % seq)
                return True

            translation = _vec(x, y, z)
            focal_point = _vec_add(neutral_focal_point, translation)

            delta = _euler_rotation_degrees(rx, ry, rz, order=EULER_ORDER)
            new_offset = _rot_vec(delta, neutral_offset)
            new_offset = _force_length(new_offset, neutral_orbit_distance)
            new_position = _vec_add(focal_point, new_offset)

            if ALLOW_ROLL:
                up = _normalize(_rot_vec(delta, neutral_up))
            else:
                up = neutral_up

            cam.position.setValue(new_position)
            point_at_ok = _camera_point_at(cam, focal_point, up)

            _set_camera_distance_fields(
                cam,
                focal_distance=neutral_orbit_distance,
                height_angle=self._neutral.get("height_angle"),
            )

            try:
                actual_position = _copy_vec(cam.position.getValue())
                actual_rotation = _copy_rot(cam.orientation.getValue())
                actual_forward = _normalize(_rot_vec(actual_rotation, _vec(0.0, 0.0, -1.0)))
                actual_focus = _vec_add(actual_position, _vec_scale(actual_forward, neutral_orbit_distance))
                focus_error = _vec_length(_vec_sub(actual_focus, focal_point))
                if focus_error > max(0.001, neutral_orbit_distance * 0.001):
                    warning = (
                        "Gyroglide warning: camera focus appears off by %.6f. "
                        "Target focal point %s, actual %s"
                        % (focus_error, _fmt_vec(focal_point), _fmt_vec(actual_focus))
                    )
                    _err(warning)
                    _log(warning)
            except Exception as exc:
                _log("Focus red-team check failed: %s" % exc)

            self._maybe_save_committable_camera(cam, rx, ry, rz, x, y, z)

            _redraw()

            self._applies_ok += 1
            self._last_apply_error = None

            if LOG_EVERY_APPLY:
                _log(
                    "Apply ok seq=%s rxryrz=%s xyz=%s pos=%s focal=%s pointAt=%s"
                    % (
                        seq,
                        (rx, ry, rz),
                        (x, y, z),
                        _fmt_vec(new_position),
                        _fmt_vec(focal_point),
                        point_at_ok,
                    )
                )

            return True

        except Exception as exc:
            self._applies_failed += 1
            self._last_apply_error = "Could not apply camera motion: %s" % exc
            self._last_error = self._last_apply_error
            _err(self._last_apply_error)
            _err(traceback.format_exc())
            _log(self._last_apply_error)
            _log(traceback.format_exc())
            return False

    def _maybe_save_committable_camera(self, cam, rx, ry, rz, x, y, z):
        rot_mag = max(abs(rx), abs(ry), abs(rz))
        trans_mag = max(abs(x), abs(y), abs(z))

        if (
            rot_mag <= COMMITTABLE_ROTATION_EPSILON_DEG
            and trans_mag <= COMMITTABLE_TRANSLATION_EPSILON
        ):
            return False

        snap = _snapshot_camera(cam)
        if snap is None:
            return False

        self._last_committable_camera = snap
        self._last_committable_at = time.time()
        self._last_committable_motion = (rx, ry, rz, x, y, z)

        if LOG_EVERY_APPLY:
            _log(
                "Saved committable camera pose motion=%s pos=%s"
                % (
                    self._last_committable_motion,
                    _fmt_vec(snap["position"]),
                )
            )

        return True

    def _cleanup_socket(self):
        sock = self._sock
        self._sock = None
        if sock is not None:
            try:
                sock.close()
            except Exception:
                pass


def start(host=DEFAULT_HOST, port=DEFAULT_PORT):
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl.start(host=host, port=port)


def stop():
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl.stop()


def toggle(host=DEFAULT_HOST, port=DEFAULT_PORT):
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl.toggle(host=host, port=port)


def recache():
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl.recache(reset_phone_baseline=True)


def commit():
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl._commit_saved_or_current_camera_as_neutral(reason="manual")


def status():
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl.status()


def debug():
    global _ctl
    if _ctl is None:
        _ctl = GyroglideController()
    return _ctl.debug()


def tail_log(lines=80):
    try:
        with open(LOG_PATH, "r", encoding="utf-8") as f:
            all_lines = f.readlines()
        out = "".join(all_lines[-int(lines):])
        _msg(out if out else "(log is empty)")
        return out
    except Exception as exc:
        msg = "Could not read log %s: %s" % (LOG_PATH, exc)
        _err(msg)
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
    rx=20.0,
    ry=10.0,
    rz=0.0,
    x=0.0,
    y=0.0,
    z=0.0,
    host="127.0.0.1",
    port=DEFAULT_PORT,
):
    payload = json.dumps(
        {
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
    return send_test_packet(
        rx=0.0,
        ry=0.0,
        rz=0.0,
        x=0.0,
        y=0.0,
        z=0.0,
        host=host,
        port=port,
    )


def _parse_packet(text):
    text = text.strip()
    if not text:
        return None

    try:
        obj = json.loads(text)

        if isinstance(obj, dict):
            return _motion_from_dict(obj)

        if isinstance(obj, list):
            if len(obj) >= 6:
                return (
                    float(obj[0]),
                    float(obj[1]),
                    float(obj[2]),
                    float(obj[3]),
                    float(obj[4]),
                    float(obj[5]),
                )
            if len(obj) >= 3:
                return (
                    float(obj[0]),
                    float(obj[1]),
                    float(obj[2]),
                    0.0,
                    0.0,
                    0.0,
                )
    except Exception:
        pass

    parts = [p.strip() for p in text.replace(";", ",").split(",")]

    if len(parts) >= 6:
        try:
            return (
                float(parts[0]),
                float(parts[1]),
                float(parts[2]),
                float(parts[3]),
                float(parts[4]),
                float(parts[5]),
            )
        except Exception:
            return None

    if len(parts) >= 3:
        try:
            return (
                float(parts[0]),
                float(parts[1]),
                float(parts[2]),
                0.0,
                0.0,
                0.0,
            )
        except Exception:
            return None

    return None


def _motion_from_dict(obj):
    rx = ry = rz = 0.0
    x = y = z = 0.0

    if all(k in obj for k in ("rx_rad", "ry_rad", "rz_rad")):
        rx = math.degrees(float(obj["rx_rad"]))
        ry = math.degrees(float(obj["ry_rad"]))
        rz = math.degrees(float(obj["rz_rad"]))
    elif all(k in obj for k in ("roll_rad", "pitch_rad", "yaw_rad")):
        rx = math.degrees(float(obj["roll_rad"]))
        ry = math.degrees(float(obj["pitch_rad"]))
        rz = math.degrees(float(obj["yaw_rad"]))
    elif all(k in obj for k in ("rx", "ry", "rz")):
        rx = float(obj["rx"])
        ry = float(obj["ry"])
        rz = float(obj["rz"])
    elif all(k in obj for k in ("roll", "pitch", "yaw")):
        rx = float(obj["roll"])
        ry = float(obj["pitch"])
        rz = float(obj["yaw"])
    elif all(k in obj for k in ("alpha", "beta", "gamma")):
        rx = float(obj["alpha"])
        ry = float(obj["beta"])
        rz = float(obj["gamma"])

    if "x" in obj:
        x = float(obj["x"])
    if "y" in obj:
        y = float(obj["y"])
    if "z" in obj:
        z = float(obj["z"])

    if "tx" in obj:
        x = float(obj["tx"])
    if "ty" in obj:
        y = float(obj["ty"])
    if "tz" in obj:
        z = float(obj["tz"])

    return rx, ry, rz, x, y, z


def _is_zero_motion(rx, ry, rz, x, y, z):
    return (
        abs(rx) <= COMMITTABLE_ROTATION_EPSILON_DEG
        and abs(ry) <= COMMITTABLE_ROTATION_EPSILON_DEG
        and abs(rz) <= COMMITTABLE_ROTATION_EPSILON_DEG
        and abs(x) <= COMMITTABLE_TRANSLATION_EPSILON
        and abs(y) <= COMMITTABLE_TRANSLATION_EPSILON
        and abs(z) <= COMMITTABLE_TRANSLATION_EPSILON
    )


def _unwrap_one(prev_wrapped, prev_continuous, new_wrapped):
    prev_wrapped = float(prev_wrapped)
    prev_continuous = float(prev_continuous)
    new_wrapped = float(new_wrapped)

    raw_delta = new_wrapped - prev_wrapped
    delta = (raw_delta + 180.0) % 360.0 - 180.0

    if delta == -180.0 and raw_delta > 0.0:
        delta = 180.0

    return prev_continuous + delta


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


def _redraw():
    try:
        view = _get_active_view()
        if view is not None:
            view.redraw()
    except Exception:
        pass


def _snapshot_camera(cam):
    try:
        position = _copy_vec(cam.position.getValue())
        rotation = _copy_rot(cam.orientation.getValue())

        focal_distance = _safe_get_field(cam, "focalDistance")
        if focal_distance is None or float(focal_distance) <= ZERO_EPSILON:
            focal_distance = FALLBACK_FOCAL_DISTANCE
        focal_distance = float(focal_distance)

        height_angle = _safe_get_field(cam, "heightAngle")

        return {
            "position": position,
            "rotation": rotation,
            "focal_distance": focal_distance,
            "height_angle": height_angle,
        }
    except Exception:
        _log("Camera snapshot failed:\n%s" % traceback.format_exc())
        return None


def _apply_camera_snapshot(cam, snap):
    cam.position.setValue(snap["position"])
    cam.orientation.setValue(snap["rotation"])

    if hasattr(cam, "focalDistance"):
        try:
            cam.focalDistance.setValue(float(snap["focal_distance"]))
        except Exception:
            pass

    if snap.get("height_angle") is not None and hasattr(cam, "heightAngle"):
        try:
            cam.heightAngle.setValue(snap["height_angle"])
        except Exception:
            pass


def _neutral_from_snapshot(snap):
    try:
        position = _copy_vec(snap["position"])
        rotation = _copy_rot(snap["rotation"])

        forward = _normalize(_rot_vec(rotation, _vec(0.0, 0.0, -1.0)))
        up = _normalize(_rot_vec(rotation, _vec(0.0, 1.0, 0.0)))
        right = _normalize(_rot_vec(rotation, _vec(1.0, 0.0, 0.0)))

        focal_distance = float(snap.get("focal_distance") or FALLBACK_FOCAL_DISTANCE)
        if focal_distance <= ZERO_EPSILON:
            focal_distance = FALLBACK_FOCAL_DISTANCE

        focal_point = _vec_add(position, _vec_scale(forward, focal_distance))
        offset = _vec_sub(position, focal_point)
        orbit_distance = _vec_length(offset)

        if orbit_distance <= ZERO_EPSILON:
            return None

        return {
            "position": position,
            "rotation": rotation,
            "forward": forward,
            "up": up,
            "right": right,
            "focal_point": focal_point,
            "offset": offset,
            "orbit_distance": orbit_distance,
            "height_angle": snap.get("height_angle"),
            "focal_distance": focal_distance,
        }
    except Exception:
        _log("Neutral from snapshot failed:\n%s" % traceback.format_exc())
        return None


def _set_camera_distance_fields(cam, focal_distance, height_angle=None):
    if hasattr(cam, "focalDistance"):
        try:
            cam.focalDistance.setValue(float(focal_distance))
        except Exception:
            pass

    if height_angle is not None and hasattr(cam, "heightAngle"):
        try:
            cam.heightAngle.setValue(height_angle)
        except Exception:
            pass


def _camera_point_at(cam, focal_point, up):
    up = _normalize(up)

    try:
        cam.pointAt(focal_point, up)
        return True
    except TypeError:
        pass
    except Exception:
        pass

    try:
        cam.pointAt(focal_point)
        return True
    except Exception:
        pass

    rot = _look_at_rotation_fallback(_copy_vec(cam.position.getValue()), focal_point, up)
    cam.orientation.setValue(rot)
    return False


def _look_at_rotation_fallback(camera_position, target_position, up_hint):
    forward = _normalize(_vec_sub(target_position, camera_position))
    if _vec_length(forward) <= ZERO_EPSILON:
        return _identity_rotation()

    up = _normalize(up_hint)
    if _vec_length(up) <= ZERO_EPSILON:
        up = _vec(0.0, 0.0, 1.0)

    if abs(_vec_dot(forward, up)) > 0.98:
        up = _vec(0.0, 0.0, 1.0)
        if abs(_vec_dot(forward, up)) > 0.98:
            up = _vec(0.0, 1.0, 0.0)

    z_axis = _normalize(_vec_scale(forward, -1.0))
    x_axis = _normalize(_vec_cross(up, z_axis))
    y_axis = _normalize(_vec_cross(z_axis, x_axis))

    try:
        matrix = coin.SbMatrix(
            x_axis[0], y_axis[0], z_axis[0], 0.0,
            x_axis[1], y_axis[1], z_axis[1], 0.0,
            x_axis[2], y_axis[2], z_axis[2], 0.0,
            0.0,       0.0,       0.0,       1.0,
        )
        rot = coin.SbRotation()
        rot.setValue(matrix)
        return rot
    except Exception:
        pass

    try:
        return coin.SbRotation(_vec(0.0, 0.0, -1.0), forward)
    except Exception:
        return _identity_rotation()


def _vec(x, y, z):
    if coin is None:
        raise RuntimeError("pivy.coin is not available")
    return coin.SbVec3f(float(x), float(y), float(z))


def _copy_vec(v):
    try:
        return coin.SbVec3f(v[0], v[1], v[2])
    except Exception:
        pass

    try:
        g = v.getValue()
        return coin.SbVec3f(g[0], g[1], g[2])
    except Exception:
        pass

    try:
        return coin.SbVec3f(float(v.x), float(v.y), float(v.z))
    except Exception:
        pass

    return coin.SbVec3f(v)


def _copy_rot(r):
    try:
        return coin.SbRotation(r)
    except Exception:
        pass

    try:
        q = r.getValue()
        if len(q) == 4:
            return coin.SbRotation(float(q[0]), float(q[1]), float(q[2]), float(q[3]))
    except Exception:
        pass

    return r


def _rot_vec(r, v):
    try:
        return r.multVec(v)
    except TypeError:
        out = coin.SbVec3f()
        r.multVec(v, out)
        return out


def _mul_rot(a, b):
    try:
        return a * b
    except Exception:
        pass

    try:
        out = coin.SbRotation(a)
        out.multRight(b)
        return out
    except Exception:
        pass

    try:
        out = coin.SbRotation(b)
        out.multLeft(a)
        return out
    except Exception:
        pass

    raise RuntimeError("Could not multiply SbRotation objects")


def _axis_rot_degrees(axis, deg):
    return coin.SbRotation(axis, math.radians(float(deg)))


def _identity_rotation():
    return coin.SbRotation(_vec(0.0, 0.0, 1.0), 0.0)


def _euler_rotation_degrees(rx, ry, rz, order="ZYX"):
    rxr = _axis_rot_degrees(_vec(1.0, 0.0, 0.0), rx)
    ryr = _axis_rot_degrees(_vec(0.0, 1.0, 0.0), ry)
    rzr = _axis_rot_degrees(_vec(0.0, 0.0, 1.0), rz)

    rotations = {
        "X": rxr,
        "Y": ryr,
        "Z": rzr,
    }

    result = _identity_rotation()

    for axis_name in order:
        result = _mul_rot(result, rotations[axis_name])

    return result


def _force_length(v, wanted_length):
    current_length = _vec_length(v)
    if current_length <= ZERO_EPSILON:
        return v
    return _vec_scale(v, float(wanted_length) / current_length)


def _vec_add(a, b):
    ax, ay, az = _vec_tuple(a)
    bx, by, bz = _vec_tuple(b)
    return _vec(ax + bx, ay + by, az + bz)


def _vec_sub(a, b):
    ax, ay, az = _vec_tuple(a)
    bx, by, bz = _vec_tuple(b)
    return _vec(ax - bx, ay - by, az - bz)


def _vec_scale(v, s):
    x, y, z = _vec_tuple(v)
    return _vec(x * s, y * s, z * s)


def _vec_length(v):
    x, y, z = _vec_tuple(v)
    return math.sqrt(x * x + y * y + z * z)


def _vec_cross(a, b):
    ax, ay, az = _vec_tuple(a)
    bx, by, bz = _vec_tuple(b)
    return _vec(
        ay * bz - az * by,
        az * bx - ax * bz,
        ax * by - ay * bx,
    )


def _vec_dot(a, b):
    ax, ay, az = _vec_tuple(a)
    bx, by, bz = _vec_tuple(b)
    return ax * bx + ay * by + az * bz


def _normalize(v):
    try:
        out = coin.SbVec3f(v)
    except Exception:
        out = _copy_vec(v)

    try:
        length = out.length()
    except Exception:
        length = _vec_length(out)

    if not length or length <= ZERO_EPSILON:
        return out

    try:
        out.normalize()
        return out
    except Exception:
        x, y, z = _vec_tuple(out)
        return _vec(x / length, y / length, z / length)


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


def _fmt_vec(v):
    x, y, z = _vec_tuple(v)
    return "(%.6f, %.6f, %.6f)" % (x, y, z)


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

_msg(
    "gyroglide_freecad loaded. "
    "Mode: current view is zero; first phone packet becomes baseline; "
    "last useful applied camera pose is committed when stream stops; "
    "zero-return packets are debounced to prevent stop flicker. "
    "Logging enabled at: %s. "
    "Use debug(), status(), tail_log(), commit()." % LOG_PATH
)
_log("Module loaded")
