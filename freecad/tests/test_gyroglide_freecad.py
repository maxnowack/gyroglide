"""Pure tests for the FreeCAD plugin: run with `python3 -I -m unittest discover -s tests` from freecad/."""

import math
import os
import sys
import unittest

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import gyroglide_freecad as g  # noqa: E402

g.LOG_TO_FILE = False


def front_view(distance=10.0, ortho=False):
    """Camera on -Y looking at the origin along +Y, world Z up (FreeCAD's front view)."""
    return {
        "position": (0.0, -distance, 0.0),
        "orientation": g._q_from_axis_angle((1.0, 0.0, 0.0), 90.0),
        "focal_distance": distance,
        "ortho": ortho,
        "height": 20.0 if ortho else None,
        "height_angle": None if ortho else math.radians(45.0),
    }


def forward(pose):
    return g._q_rotate(pose["orientation"], (0.0, 0.0, -1.0))


def focal(pose):
    return g._v_add(pose["position"], g._v_scale(forward(pose), pose["focal_distance"]))


def velocity(rx=0.0, ry=0.0, rz=0.0, x=0.0, y=0.0, z=0.0):
    return (rx, ry, rz, x, y, z)


class VecAssert(unittest.TestCase):
    def assertVec(self, a, b, places=6):
        for i in range(3):
            self.assertAlmostEqual(a[i], b[i], places=places, msg="%s != %s" % (a, b))


class FreeRotationTests(VecAssert):
    def test_free_rotation_is_the_default(self):
        self.assertFalse(g.TURNTABLE)

    def test_positive_ry_turns_the_models_front_to_the_right(self):
        pose = g._integrate_camera_pose(front_view(), velocity(ry=90.0), 1.0)
        self.assertVec(pose["position"], (-10.0, 0.0, 0.0))
        self.assertVec(forward(pose), (1.0, 0.0, 0.0))

    def test_positive_rx_tips_the_models_top_toward_the_viewer(self):
        pose = g._integrate_camera_pose(front_view(), velocity(rx=30.0), 1.0)
        self.assertGreater(pose["position"][2], 0.0)
        self.assertLess(forward(pose)[2], 0.0)

    def test_positive_rz_rolls_the_model_counterclockwise_on_screen(self):
        pose = g._integrate_camera_pose(front_view(), velocity(rz=90.0), 1.0)
        self.assertVec(g._q_rotate(pose["orientation"], (0.0, 1.0, 0.0)), (1.0, 0.0, 0.0))
        self.assertVec(pose["position"], (0.0, -10.0, 0.0))

    def test_tipping_goes_over_the_top_without_a_lock(self):
        pose = front_view()
        for _ in range(60):
            pose = g._integrate_camera_pose(pose, velocity(rx=180.0), 1.0 / 60.0)
        # 180° over the top: the camera now looks at the back, upside down.
        self.assertVec(pose["position"], (0.0, 10.0, 0.0), places=5)
        self.assertVec(forward(pose), (0.0, -1.0, 0.0), places=5)
        self.assertVec(g._q_rotate(pose["orientation"], (0.0, 1.0, 0.0)), (0.0, 0.0, -1.0), places=5)

    def test_turn_follows_the_screen_after_a_roll(self):
        # After rolling 90°, the screen's up axis is world +X, so turning
        # about it orbits the camera in the world's Y-Z plane.
        pose = g._integrate_camera_pose(front_view(), velocity(rz=90.0), 1.0)
        pose = g._integrate_camera_pose(pose, velocity(ry=90.0), 1.0)
        self.assertAlmostEqual(pose["position"][0], 0.0, places=6)
        self.assertAlmostEqual(g._v_length(pose["position"]), 10.0, places=6)

    def test_orbit_keeps_focal_point_and_distance(self):
        pose = front_view()
        for _ in range(100):
            pose = g._integrate_camera_pose(pose, velocity(rx=20.0, ry=35.0, rz=-15.0), 0.016)
        self.assertVec(focal(pose), (0.0, 0.0, 0.0), places=5)
        self.assertAlmostEqual(g._v_length(pose["position"]), 10.0, places=5)


class TurntableTests(VecAssert):
    def setUp(self):
        g.TURNTABLE = True

    def tearDown(self):
        g.TURNTABLE = False

    def test_positive_ry_turns_the_models_front_to_the_right(self):
        # The model turns +90° about world up, so the camera orbits to -X and
        # now looks at what was the model's -X side, which turned to the front.
        pose = g._integrate_camera_pose(front_view(), velocity(ry=90.0), 1.0)
        self.assertVec(pose["position"], (-10.0, 0.0, 0.0))
        self.assertVec(forward(pose), (1.0, 0.0, 0.0))

    def test_orbit_keeps_focal_point_and_distance(self):
        pose = front_view()
        for _ in range(100):
            pose = g._integrate_camera_pose(pose, velocity(rx=20.0, ry=35.0), 0.016)
        self.assertVec(focal(pose), (0.0, 0.0, 0.0), places=5)
        self.assertAlmostEqual(g._v_length(pose["position"]), 10.0, places=5)

    def test_turning_and_tipping_never_tilt_the_horizon(self):
        pose = front_view()
        for _ in range(200):
            pose = g._integrate_camera_pose(pose, velocity(rx=15.0, ry=40.0), 0.016)
        right = g._q_rotate(pose["orientation"], (1.0, 0.0, 0.0))
        self.assertAlmostEqual(right[2], 0.0, places=6)

    def test_positive_rz_rolls_the_model_counterclockwise_on_screen(self):
        # The model's +X side, on the right of the screen, rolls up to the
        # top: the camera's up axis now points along world +X.
        pose = g._integrate_camera_pose(front_view(), velocity(rz=90.0), 1.0)
        self.assertVec(g._q_rotate(pose["orientation"], (0.0, 1.0, 0.0)), (1.0, 0.0, 0.0))
        self.assertVec(forward(pose), (0.0, 1.0, 0.0))
        self.assertVec(pose["position"], (0.0, -10.0, 0.0))

    def test_positive_rx_tips_the_models_top_toward_the_viewer(self):
        # Seeing more of the top means the camera rises above the model.
        pose = g._integrate_camera_pose(front_view(), velocity(rx=30.0), 1.0)
        self.assertGreater(pose["position"][2], 0.0)
        self.assertLess(forward(pose)[2], 0.0)

    def test_pitch_stops_short_of_the_pole(self):
        pose = front_view()
        for _ in range(400):
            pose = g._integrate_camera_pose(pose, velocity(rx=300.0), 0.05)
        limit = math.cos(math.radians(g.POLE_MARGIN_DEGREES))
        self.assertLessEqual(abs(forward(pose)[2]), limit + 1e-9)
        self.assertLess(forward(pose)[2], 0.0)  # still looking down, not flipped over

    def test_pitch_can_leave_the_exact_top_view(self):
        top = {
            "position": (0.0, 0.0, 10.0),
            "orientation": g._Q_IDENTITY,  # looks down -Z
            "focal_distance": 10.0,
            "ortho": False,
            "height": None,
            "height_angle": math.radians(45.0),
        }
        pose = g._integrate_camera_pose(top, velocity(rx=-30.0), 1.0)
        self.assertGreater(abs(forward(pose)[1]), 0.1)


class PanZoomTests(VecAssert):
    def test_positive_x_moves_the_model_right(self):
        # The model moves right on screen when the camera moves left (-X).
        pose = g._integrate_camera_pose(front_view(), velocity(x=0.5), 1.0)
        visible = 2.0 * 10.0 * math.tan(math.radians(22.5))
        self.assertVec(pose["position"], (-0.5 * visible, -10.0, 0.0))

    def test_positive_y_moves_the_model_up(self):
        pose = g._integrate_camera_pose(front_view(ortho=True), velocity(y=0.25), 1.0)
        self.assertVec(pose["position"], (0.0, -10.0, -5.0))

    def test_positive_z_zooms_in_on_a_perspective_camera(self):
        pose = g._integrate_camera_pose(front_view(), velocity(z=math.log(2.0)), 1.0)
        self.assertAlmostEqual(pose["focal_distance"], 5.0, places=6)
        self.assertVec(focal(pose), (0.0, 0.0, 0.0))

    def test_positive_z_zooms_in_on_an_orthographic_camera(self):
        pose = g._integrate_camera_pose(front_view(ortho=True), velocity(z=math.log(2.0)), 1.0)
        self.assertAlmostEqual(pose["height"], 10.0, places=6)
        self.assertVec(pose["position"], (0.0, -10.0, 0.0))


class PacketTests(unittest.TestCase):
    def test_v1_frame_parses_to_wire_counts(self):
        text = '{"magic":"GYROGLIDE","version":1,"rx":10,"ry":-20,"rz":0,"x":1,"y":2,"z":3}'
        self.assertEqual(g._parse_packet(text), (10.0, -20.0, 0.0, 1.0, 2.0, 3.0))

    def test_v0_frame_is_refused(self):
        self.assertIsNone(g._parse_packet('{"version":0,"rx":120,"ry":-40,"rz":12}'))

    def test_unreadable_version_is_refused(self):
        self.assertIsNone(g._parse_packet('{"version":"one","rx":1}'))

    def test_non_finite_values_are_refused(self):
        self.assertIsNone(g._parse_packet('{"version":1,"rx":NaN}'))
        self.assertIsNone(g._parse_packet("inf,0,0"))

    def test_garbage_is_refused(self):
        for text in ("", "hello", "1,2", "[1]", "42", '"text"', "null"):
            self.assertIsNone(g._parse_packet(text), text)

    def test_axes_are_clamped(self):
        self.assertEqual(g._parse_packet("[9999,-9999,0]"), (350.0, -350.0, 0.0, 0.0, 0.0, 0.0))

    def test_console_shapes_are_accepted(self):
        self.assertEqual(g._parse_packet("1, 2, 3"), (1.0, 2.0, 3.0, 0.0, 0.0, 0.0))
        self.assertEqual(g._parse_packet("[1,2,3,4,5,6]"), (1.0, 2.0, 3.0, 4.0, 5.0, 6.0))

    def test_wire_units(self):
        self.assertEqual(
            g._velocity_from_wire((10.0, 0.0, 0.0, 50.0, 0.0, 100.0)),
            (20.0, 0.0, 0.0, 0.5, 0.0, 1.0),
        )


class TimingTests(unittest.TestCase):
    def test_stream_goes_stale_after_150_ms(self):
        self.assertFalse(g._is_stale(10.0, 10.1))
        self.assertTrue(g._is_stale(10.0, 10.2))
        self.assertTrue(g._is_stale(None, 10.0))

    def test_late_tick_is_capped(self):
        self.assertEqual(g._tick_seconds(10.0, 11.0), g.MAX_TICK_SECONDS)
        self.assertEqual(g._tick_seconds(10.0, 9.0), 0.0)


class ButtonTests(unittest.TestCase):
    def test_buttons_are_read_from_a_v1_frame(self):
        self.assertEqual(g._parse_buttons('{"version":1,"rx":0,"buttons":1}'), 1)

    def test_missing_or_invalid_buttons_read_as_none(self):
        for text in ('{"version":1}', '{"buttons":-1}', '{"buttons":"1"}', '{"buttons":true}', "1,2,3", "garbage"):
            self.assertEqual(g._parse_buttons(text), 0, text)

    def test_fit_all_runs_once_per_rising_edge(self):
        self.assertTrue(g._rose(0, 1, g.BUTTON_FIT_ALL))
        self.assertFalse(g._rose(1, 1, g.BUTTON_FIT_ALL))
        self.assertFalse(g._rose(1, 0, g.BUTTON_FIT_ALL))
        self.assertFalse(g._rose(0, 2, g.BUTTON_FIT_ALL))


def right(pose):
    return g._q_rotate(pose["orientation"], (1.0, 0.0, 0.0))


def up(pose):
    return g._q_rotate(pose["orientation"], (0.0, 1.0, 0.0))


def tilted(pose, rx=0.0, ry=0.0, rz=0.0):
    """The pose after the model turned by the given degrees."""
    return g._integrate_camera_pose(pose, velocity(rx=rx, ry=ry, rz=rz), 1.0)


class ViewTests(VecAssert):
    # Screen right of each standard view, as FreeCAD shows it.
    EXPECTED_RIGHT = {
        "front": (1.0, 0.0, 0.0),
        "back": (-1.0, 0.0, 0.0),
        "left": (0.0, -1.0, 0.0),
        "right": (0.0, 1.0, 0.0),
        "top": (1.0, 0.0, 0.0),
        "bottom": (1.0, 0.0, 0.0),
    }

    def test_every_view_has_its_direction_and_up_and_keeps_the_focal_point(self):
        start = tilted(front_view(), rx=23.0, ry=-71.0, rz=12.0)
        for name, (direction, screen_up) in g.STANDARD_VIEWS.items():
            pose = g._view_command_pose(start, name)
            self.assertVec(forward(pose), direction)
            self.assertVec(up(pose), screen_up)
            self.assertVec(focal(pose), focal(start))
            self.assertAlmostEqual(pose["focal_distance"], start["focal_distance"])
            if name in self.EXPECTED_RIGHT:
                self.assertVec(right(pose), self.EXPECTED_RIGHT[name])

    def test_isometric_looks_from_front_right_top(self):
        pose = g._view_command_pose(front_view(), "isometric")
        camera = g._v_sub(pose["position"], focal(pose))
        self.assertGreater(camera[0], 0.0)
        self.assertLess(camera[1], 0.0)
        self.assertGreater(camera[2], 0.0)
        self.assertAlmostEqual(right(pose)[2], 0.0)

    def test_view_bits_are_bits_one_to_eight(self):
        bits = [bit for bit, _ in g.VIEW_BUTTONS]
        self.assertEqual(bits, [1 << i for i in range(1, 9)])
        self.assertTrue(g._rose(0, g.BUTTON_VIEW_TOP, g.BUTTON_VIEW_TOP))
        self.assertFalse(g._rose(0, g.BUTTON_VIEW_TOP, g.BUTTON_FIT_ALL))

    def test_level_keeps_the_direction_and_straightens_the_horizon(self):
        start = tilted(tilted(front_view(), rx=-20.0), rz=35.0)
        pose = g._view_command_pose(start, "level")
        self.assertVec(forward(pose), forward(start))
        self.assertAlmostEqual(right(pose)[2], 0.0)
        self.assertGreater(up(pose)[2], 0.0)

    def test_level_looking_straight_down_squares_to_an_axis(self):
        start = tilted(g._view_command_pose(front_view(), "top"), rz=30.0)
        pose = g._view_command_pose(start, "level")
        self.assertVec(forward(pose), (0.0, 0.0, -1.0))
        self.assertVec(up(pose), (0.0, 1.0, 0.0))

    def test_animation_turns_about_the_focal_point_and_arrives(self):
        start = front_view()
        target = g._view_command_pose(start, "top")
        half = g._interpolate_pose(start, target, 0.5)
        self.assertVec(focal(half), focal(start))
        self.assertAlmostEqual(g._v_length(g._v_sub(half["position"], focal(start))), 10.0)
        self.assertIs(g._interpolate_pose(start, target, 1.0), target)
        self.assertAlmostEqual(g._ease(0.0), 0.0)
        self.assertAlmostEqual(g._ease(1.0), 1.0)


class SnapTests(VecAssert):
    def test_cone_holds_views_within_the_snap_angle_only(self):
        self.assertEqual(g._snap_candidate(tilted(front_view(), ry=g.SNAP_CONE_DEGREES - 1.0), 6.0), "front")
        self.assertIsNone(g._snap_candidate(tilted(front_view(), ry=g.SNAP_CONE_DEGREES + 1.0), 6.0))
        iso = g._view_command_pose(front_view(), "isometric")
        self.assertEqual(g._snap_candidate(tilted(iso, rx=3.0), 6.0), "isometric")
        self.assertEqual(g._snap_candidate(g._view_command_pose(front_view(), "bottom"), 6.0), "bottom")

    def test_snap_lands_exactly_with_up_on_the_nearest_axis(self):
        near = tilted(tilted(front_view(), ry=4.0, rx=-3.0), rz=20.0)
        pose = g._snapped_pose(near)
        self.assertVec(forward(pose), (0.0, 1.0, 0.0))
        self.assertVec(up(pose), (0.0, 0.0, 1.0))
        self.assertVec(focal(pose), focal(near))
        self.assertIsNone(g._snapped_pose(tilted(front_view(), ry=30.0)))

    def test_feedback_datagram_is_a_v1_json_object(self):
        import json

        obj = json.loads(g._feedback_datagram("detent", "top").decode("utf-8"))
        self.assertEqual(obj, {"magic": "GYROGLIDE", "version": 1, "type": "feedback", "event": "detent", "view": "top"})


class FakeCamera:
    def __init__(self, pose):
        self.pose = pose


class ControllerSnapTests(VecAssert):
    """The controller's detent and snap decisions, with the FreeCAD camera faked."""

    def setUp(self):
        self.camera = FakeCamera(front_view())
        self.feedback = []
        self.saved = {name: getattr(g, name) for name in ("_get_camera", "_read_camera_pose", "_write_camera_pose", "_redraw")}
        g._get_camera = lambda: self.camera
        g._read_camera_pose = lambda cam: cam.pose
        g._write_camera_pose = lambda cam, pose: setattr(cam, "pose", pose)
        g._redraw = lambda: None
        self.ctl = g.GyroglideController()
        self.ctl.running = True
        self.ctl._send_feedback = lambda event, view: self.feedback.append((event, view))

    def tearDown(self):
        for name, value in self.saved.items():
            setattr(g, name, value)

    def stream(self, ry, seconds, now):
        """Feed a turn of ry (wire counts) for `seconds` in 16 ms ticks, starting at `now`."""
        self.ctl._velocity = g._velocity_from_wire((0, ry, 0, 0, 0, 0))
        t = now
        while t < now + seconds:
            self.ctl._last_packet_at = t
            self.ctl._last_tick_at = t - 0.016
            with _clock(t):
                self.ctl._on_gui_timer()
            t += 0.016
        return t

    def stop(self, now):
        self.ctl._velocity = g.ZERO_VELOCITY
        for i in range(30):
            t = now + i * 0.016
            self.ctl._last_tick_at = t - 0.016
            with _clock(t):
                self.ctl._on_gui_timer()

    def test_a_stream_starting_inside_a_cone_reports_nothing_until_it_reenters(self):
        t = self.stream(ry=5, seconds=0.3, now=100.0)  # 10 deg/s for 0.3 s: stays inside front
        self.assertEqual(self.feedback, [])
        t = self.stream(ry=100, seconds=1.0, now=t)  # 200 deg/s: leaves front, passes right
        self.assertIn(("detent", "left"), self.feedback)
        self.assertEqual(len([f for f in self.feedback if f == ("detent", "left")]), 1)

    def test_stopping_inside_a_cone_snaps_exactly_and_reports(self):
        self.camera.pose = tilted(front_view(), ry=20.0)
        t = self.stream(ry=-30, seconds=0.3, now=200.0)  # -60 deg/s for 0.3 s: 2 deg from front
        self.assertIn(("detent", "front"), self.feedback)
        self.stop(t)
        self.assertEqual(self.feedback[-1], ("snapped", "front"))
        self.assertVec(forward(self.camera.pose), (0.0, 1.0, 0.0))
        self.assertVec(up(self.camera.pose), (0.0, 0.0, 1.0))

    def hold(self, seconds, now):
        """The thumb holds a still phone: zero frames keep arriving."""
        self.ctl._velocity = g.ZERO_VELOCITY
        t = now
        while t < now + seconds:
            self.ctl._last_packet_at = t
            self.ctl._last_tick_at = t - 0.016
            with _clock(t):
                self.ctl._on_gui_timer()
            t += 0.016
        return t

    def test_holding_still_inside_a_cone_does_not_snap_until_the_stream_ends(self):
        self.camera.pose = tilted(front_view(), ry=20.0)
        t = self.stream(ry=-30, seconds=0.3, now=400.0)
        t = self.hold(1.0, t)
        t = self.stream(ry=1, seconds=0.1, now=t)
        t = self.hold(1.0, t)
        self.assertEqual(self.feedback, [("detent", "front")])
        self.stop(t)
        self.assertEqual(self.feedback, [("detent", "front"), ("snapped", "front")])

    def test_leaving_a_cone_reports_an_exit_once(self):
        t = self.stream(ry=50, seconds=0.5, now=500.0)  # starts inside front, leaves it
        self.assertEqual(self.feedback, [("exit", "front")])

    def test_stopping_outside_every_cone_does_not_snap(self):
        t = self.stream(ry=-50, seconds=0.3, now=300.0)  # 30 deg away from front
        before = self.camera.pose
        self.stop(t)
        self.assertNotIn("snapped", [e for e, _ in self.feedback])
        self.assertIs(self.camera.pose, before)


class _clock:
    """Pins the plugin's time.time() to a value."""

    def __init__(self, value):
        self.value = value

    def __enter__(self):
        self.saved = g.time.time
        g.time.time = lambda: self.value

    def __exit__(self, *exc):
        g.time.time = self.saved


if __name__ == "__main__":
    unittest.main()
