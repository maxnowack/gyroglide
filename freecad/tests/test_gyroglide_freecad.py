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


if __name__ == "__main__":
    unittest.main()
