using System;
using Gyroglide.Core;
using Xunit;

namespace Gyroglide.Core.Tests
{
    public class CameraMathTests
    {
        /// <summary>Camera on -Y looking at the origin along +Y, world Z up (Rhino's Front view).</summary>
        private static CameraPose Front(bool parallel = false) => new(
            Location: new Vec3(0, -10, 0),
            Target: new Vec3(0, 0, 0),
            Up: new Vec3(0, 0, 1),
            IsParallel: parallel,
            ParallelHeight: parallel ? 20.0 : 0.0,
            TanHalfFov: Math.Tan(22.5 * Math.PI / 180.0));

        private static Velocity V(double rx = 0, double ry = 0, double rz = 0, double x = 0, double y = 0, double z = 0) =>
            new(rx, ry, rz, x, y, z);

        private static Vec3 Forward(CameraPose p) => (p.Target - p.Location).Normalized;

        private static void Near(Vec3 expected, Vec3 actual, int places = 6)
        {
            Assert.Equal(expected.X, actual.X, places);
            Assert.Equal(expected.Y, actual.Y, places);
            Assert.Equal(expected.Z, actual.Z, places);
        }

        [Fact]
        public void PositiveRyTurnsTheModelsFrontToTheRight()
        {
            var p = CameraMath.Integrate(Front(), V(ry: 90), 1.0);
            Near(new Vec3(-10, 0, 0), p.Location);
            Near(new Vec3(1, 0, 0), Forward(p));
        }

        [Fact]
        public void PositiveRxTipsTheModelsTopTowardTheViewer()
        {
            var p = CameraMath.Integrate(Front(), V(rx: 30), 1.0);
            Assert.True(p.Location.Z > 0);
            Assert.True(Forward(p).Z < 0);
        }

        [Fact]
        public void PositiveRzRollsTheModelCounterclockwiseOnScreen()
        {
            var p = CameraMath.Integrate(Front(), V(rz: 90), 1.0);
            Near(new Vec3(1, 0, 0), p.Up);
            Near(new Vec3(0, -10, 0), p.Location);
        }

        [Fact]
        public void TippingGoesOverTheTopWithoutALock()
        {
            var p = Front();
            for (var i = 0; i < 60; i++)
                p = CameraMath.Integrate(p, V(rx: 180), 1.0 / 60.0);
            // 180° over the top: the camera now looks at the back, upside down.
            Near(new Vec3(0, 10, 0), p.Location, 5);
            Near(new Vec3(0, -1, 0), Forward(p), 5);
            Near(new Vec3(0, 0, -1), p.Up, 5);
        }

        [Fact]
        public void TurnFollowsTheScreenAfterARoll()
        {
            // After rolling 90°, the screen's up axis is world +X, so turning
            // about it orbits the camera in the world's Y-Z plane.
            var p = CameraMath.Integrate(Front(), V(rz: 90), 1.0);
            p = CameraMath.Integrate(p, V(ry: 90), 1.0);
            Assert.Equal(0.0, p.Location.X, 6);
            Assert.Equal(10.0, p.Location.Length, 6);
        }

        [Fact]
        public void OrbitKeepsTargetDistanceAndAnOrthonormalUp()
        {
            var p = Front();
            for (var i = 0; i < 100; i++)
                p = CameraMath.Integrate(p, V(rx: 20, ry: 35, rz: -15), 0.016);
            Near(new Vec3(0, 0, 0), p.Target, 5);
            Assert.Equal(10.0, p.Location.Length, 5);
            Assert.Equal(1.0, p.Up.Length, 9);
            Assert.Equal(0.0, p.Up.Dot(Forward(p)), 9);
        }

        [Fact]
        public void PositiveXMovesTheModelRight()
        {
            // The model moves right on screen when the camera moves left (-X).
            var p = CameraMath.Integrate(Front(), V(x: 0.5), 1.0);
            var visible = 2.0 * 10.0 * Math.Tan(22.5 * Math.PI / 180.0);
            Near(new Vec3(-0.5 * visible, -10, 0), p.Location);
            Near(new Vec3(-0.5 * visible, 0, 0), p.Target);
        }

        [Fact]
        public void PositiveYMovesTheModelUp()
        {
            var p = CameraMath.Integrate(Front(parallel: true), V(y: 0.25), 1.0);
            Near(new Vec3(0, -10, -5), p.Location);
        }

        [Fact]
        public void PositiveZZoomsInOnAPerspectiveCamera()
        {
            var p = CameraMath.Integrate(Front(), V(z: Math.Log(2.0)), 1.0);
            Near(new Vec3(0, -5, 0), p.Location);
            Near(new Vec3(0, 0, 0), p.Target);
        }

        [Fact]
        public void PositiveZZoomsInOnAParallelCamera()
        {
            var p = CameraMath.Integrate(Front(parallel: true), V(z: Math.Log(2.0)), 1.0);
            Assert.Equal(10.0, p.ParallelHeight, 6);
            Near(new Vec3(0, -10, 0), p.Location);
        }

        [Fact]
        public void NoMotionLeavesThePoseAlone()
        {
            Assert.Equal(Front(), CameraMath.Integrate(Front(), Velocity.Zero, 0.0));
        }
    }
}
