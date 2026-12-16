using System;
using System.Linq;
using System.Text.Json;
using Gyroglide.Core;
using Xunit;

namespace Gyroglide.Core.Tests
{
    /// <summary>Mirrors the FreeCAD plugin's ViewTests and SnapTests.</summary>
    public class ViewsTests
    {
        private static CameraPose Front() => new(
            Location: new Vec3(0, -10, 0),
            Target: new Vec3(0, 0, 0),
            Up: new Vec3(0, 0, 1),
            IsParallel: false,
            ParallelHeight: 0.0,
            TanHalfFov: Math.Tan(22.5 * Math.PI / 180.0));

        private static CameraPose Turned(CameraPose p, double rx = 0, double ry = 0, double rz = 0) =>
            CameraMath.Integrate(p, new Velocity(rx, ry, rz, 0, 0, 0), 1.0);

        private static Vec3 Forward(CameraPose p) => (p.Target - p.Location).Normalized;

        private static Vec3 Right(CameraPose p) => Forward(p).Cross(p.Up).Normalized;

        private static void Near(Vec3 expected, Vec3 actual, int places = 6)
        {
            Assert.Equal(expected.X, actual.X, places);
            Assert.Equal(expected.Y, actual.Y, places);
            Assert.Equal(expected.Z, actual.Z, places);
        }

        [Theory]
        [InlineData("front", 1, 0, 0)]
        [InlineData("back", -1, 0, 0)]
        [InlineData("left", 0, -1, 0)]
        [InlineData("right", 0, 1, 0)]
        [InlineData("top", 1, 0, 0)]
        [InlineData("bottom", 1, 0, 0)]
        public void EveryFaceViewHasItsDirectionUpAndRightAndKeepsTheTarget(string name, double rx, double ry, double rz)
        {
            var start = Turned(Front(), rx: 23, ry: -71, rz: 12);
            var pose = Views.CommandPose(start, name);
            Near(Views.Standard[name].Forward, Forward(pose));
            Near(Views.Standard[name].Up, pose.Up);
            Near(new Vec3(rx, ry, rz), Right(pose));
            Near(start.Target, pose.Target);
            Assert.Equal((start.Target - start.Location).Length, (pose.Target - pose.Location).Length, 6);
        }

        [Fact]
        public void IsometricLooksFromFrontRightTop()
        {
            var pose = Views.CommandPose(Front(), "isometric");
            var camera = pose.Location - pose.Target;
            Assert.True(camera.X > 0 && camera.Y < 0 && camera.Z > 0);
            Assert.Equal(0.0, Right(pose).Z, 6);
        }

        [Fact]
        public void ViewCommandsAreBitsOneToEight()
        {
            Assert.Equal(Enumerable.Range(1, 8).Select(i => 1 << i), Views.Buttons.Select(b => b.Bit));
            Assert.Equal("level", Views.Buttons.Last().Name);
            Assert.DoesNotContain(Views.Buttons, b => b.Bit == Protocol.ButtonFitAll);
        }

        [Fact]
        public void LevelKeepsTheDirectionAndStraightensTheHorizon()
        {
            var start = Turned(Turned(Front(), rx: -20), rz: 35);
            var pose = Views.CommandPose(start, "level");
            Near(Forward(start), Forward(pose));
            Assert.Equal(0.0, Right(pose).Z, 6);
            Assert.True(pose.Up.Z > 0);
        }

        [Fact]
        public void LevelLookingStraightDownSquaresToAnAxis()
        {
            var start = Turned(Views.CommandPose(Front(), "top"), rz: 30);
            var pose = Views.CommandPose(start, "level");
            Near(new Vec3(0, 0, -1), Forward(pose));
            Near(new Vec3(0, 1, 0), pose.Up);
        }

        [Fact]
        public void AnimationTurnsAboutTheTargetAndArrives()
        {
            var start = Front();
            var target = Views.CommandPose(start, "top");
            var half = Views.Interpolate(start, target, 0.5);
            Near(start.Target, half.Target);
            Assert.Equal(10.0, (half.Location - half.Target).Length, 6);
            Near(new Vec3(0, 1, -1).Normalized, Forward(half));
            Assert.Equal(target, Views.Interpolate(start, target, 1.0));
            Assert.Equal(0.0, Views.Ease(0.0), 9);
            Assert.Equal(1.0, Views.Ease(1.0), 9);
        }

        [Fact]
        public void TheConeHoldsViewsWithinTheSnapAngleOnly()
        {
            Assert.Equal("front", Views.SnapCandidate(Turned(Front(), ry: Views.SnapConeDegrees - 1)));
            Assert.Null(Views.SnapCandidate(Turned(Front(), ry: Views.SnapConeDegrees + 1)));
            Assert.Equal("isometric", Views.SnapCandidate(Turned(Views.CommandPose(Front(), "isometric"), rx: 3)));
            Assert.Equal("bottom", Views.SnapCandidate(Views.CommandPose(Front(), "bottom")));
        }

        [Fact]
        public void ASnapLandsExactlyWithUpOnTheNearestAxis()
        {
            var near = Turned(Turned(Front(), ry: 4, rx: -3), rz: 20);
            var pose = Views.Snapped(near)!.Value;
            Near(new Vec3(0, 1, 0), Forward(pose));
            Near(new Vec3(0, 0, 1), pose.Up);
            Near(near.Target, pose.Target);
            Assert.Null(Views.Snapped(Turned(Front(), ry: 30)));
        }

        [Fact]
        public void FeedbackIsAVersionOneJsonObject()
        {
            using var doc = JsonDocument.Parse(Views.FeedbackDatagram("detent", "top"));
            var root = doc.RootElement;
            Assert.Equal("GYROGLIDE", root.GetProperty("magic").GetString());
            Assert.Equal(1, root.GetProperty("version").GetInt32());
            Assert.Equal("feedback", root.GetProperty("type").GetString());
            Assert.Equal("detent", root.GetProperty("event").GetString());
            Assert.Equal("top", root.GetProperty("view").GetString());
        }

        [Fact]
        public void AStreamStartingInsideAConeReportsOnlyItsExitThenTheNextDetent()
        {
            var snapper = new Snapper();
            var pose = Turned(Front(), ry: 2);
            Assert.Empty(snapper.OnMove(pose));
            Assert.Empty(snapper.OnMove(Turned(pose, ry: 1)));
            pose = Turned(pose, ry: 30);
            Assert.Equal(new[] { ("exit", "front") }, snapper.OnMove(pose));
            pose = Turned(pose, ry: 56);
            Assert.Equal(new[] { ("detent", "left") }, snapper.OnMove(pose));
            Assert.Empty(snapper.OnMove(Turned(pose, ry: 1)));
            Assert.Equal(new[] { ("exit", "left") }, snapper.OnMove(Turned(pose, ry: 20)));
        }

        [Fact]
        public void StoppingInsideAConeSnapsAndOutsideDoesNot()
        {
            var snapper = new Snapper();
            snapper.OnMove(Turned(Front(), ry: 20));
            var pose = Turned(Front(), ry: 2);
            Assert.Equal(new[] { ("detent", "front") }, snapper.OnMove(pose));
            var snap = snapper.OnStop(pose)!.Value;
            Assert.Equal("front", snap.Name);
            Near(new Vec3(0, 1, 0), Forward(snap.Target));
            Assert.False(snapper.IsMoving);

            snapper.OnMove(Turned(Front(), ry: 20));
            snapper.OnMove(Turned(Front(), ry: 30));
            Assert.Null(snapper.OnStop(Turned(Front(), ry: 30)));
        }
    }
}
