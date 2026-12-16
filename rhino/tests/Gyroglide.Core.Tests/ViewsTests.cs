using System;
using System.Linq;
using System.Text;
using System.Text.Json;
using Gyroglide.Core;
using Xunit;

namespace Gyroglide.Core.Tests
{
    /// <summary>Mirrors the FreeCAD plugin's OrientTests.</summary>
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

        private static void Near(Vec3 expected, Vec3 actual, int places = 6)
        {
            Assert.Equal(expected.X, actual.X, places);
            Assert.Equal(expected.Y, actual.Y, places);
            Assert.Equal(expected.Z, actual.Z, places);
        }

        private static readonly double S3 = 1.0 / Math.Sqrt(3.0);
        private static readonly double S6 = 1.0 / Math.Sqrt(6.0);
        private static readonly (Vec3 Forward, Vec3 Up) Top = (new Vec3(0, 0, -1), new Vec3(0, 1, 0));
        private static readonly (Vec3 Forward, Vec3 Up) Iso = (new Vec3(-S3, S3, -S3), new Vec3(-S6, S6, 2 * S6));

        private static byte[] OrientJson(string forward, string up, string type = "orient", string magic = "GYROGLIDE", int version = 1) =>
            Encoding.UTF8.GetBytes(
                $"{{\"magic\":\"{magic}\",\"version\":{version},\"type\":\"{type}\",\"forward\":{forward},\"up\":{up}}}");

        [Fact]
        public void AnOrientLandsExactlyAndKeepsTheTargetAndDistance()
        {
            var start = Turned(Front(), rx: 23, ry: -71, rz: 12);
            foreach (var (forward, up) in new[] { Top, Iso, (new Vec3(0, 1, 0), new Vec3(0, 0, 1)) })
            {
                var pose = Views.Oriented(start, forward, up);
                Near(forward, Forward(pose));
                Near(up, pose.Up);
                Near(start.Target, pose.Target);
                Assert.Equal((start.Target - start.Location).Length, (pose.Target - pose.Location).Length, 6);
            }
        }

        [Fact]
        public void AParallelCameraKeepsItsHeight()
        {
            var start = Front() with { IsParallel = true, ParallelHeight = 12.5 };
            var pose = Views.Oriented(start, Top.Forward, Top.Up);
            Assert.True(pose.IsParallel);
            Assert.Equal(12.5, pose.ParallelHeight);
        }

        [Fact]
        public void AnimationTurnsAboutTheTargetAndArrives()
        {
            var start = Front();
            var target = Views.Oriented(start, Top.Forward, Top.Up);
            var half = Views.Interpolate(start, target, 0.5);
            Near(start.Target, half.Target);
            Assert.Equal(10.0, (half.Location - half.Target).Length, 6);
            Assert.Equal(target, Views.Interpolate(start, target, 1.0));
            Assert.Equal(0.0, Views.Ease(0.0), 9);
            Assert.Equal(1.0, Views.Ease(1.0), 9);
        }

        [Fact]
        public void AnOrientDatagramParses()
        {
            var parsed = Views.ParseOrient(OrientJson(
                "[-0.5773502692,0.5773502692,-0.5773502692]", "[-0.4082482905,0.4082482905,0.8164965809]"))!.Value;
            Near(Iso.Forward, parsed.Forward);
            Near(Iso.Up, parsed.Up);
        }

        [Theory]
        [InlineData("[0,0,-1]", "[0,1,0]", "pose", "GYROGLIDE", 1)]
        [InlineData("[0,0,-1]", "[0,1,0]", "orient", "OTHER", 1)]
        [InlineData("[0,0,-1]", "[0,1,0]", "orient", "GYROGLIDE", 2)]
        [InlineData("[0,0,-2]", "[0,1,0]", "orient", "GYROGLIDE", 1)]
        [InlineData("[0,0,-1]", "[0,0,1]", "orient", "GYROGLIDE", 1)]
        [InlineData("[0,-1]", "[0,1,0]", "orient", "GYROGLIDE", 1)]
        [InlineData("[\"0\",0,-1]", "[0,1,0]", "orient", "GYROGLIDE", 1)]
        [InlineData("[true,0,0]", "[0,1,0]", "orient", "GYROGLIDE", 1)]
        [InlineData("[0,0,-1]", "null", "orient", "GYROGLIDE", 1)]
        public void OrientRefusals(string forward, string up, string type, string magic, int version)
        {
            Assert.Null(Views.ParseOrient(OrientJson(forward, up, type, magic, version)));
        }

        [Fact]
        public void GarbageAndFramesAreNotOrients()
        {
            Assert.Null(Views.ParseOrient("garbage"u8));
            Assert.Null(Views.ParseOrient("{\"magic\":\"GYROGLIDE\",\"version\":1,\"rx\":10}"u8));
        }

        [Fact]
        public void ThePoseDatagramIsAVersionOneJsonObjectWithUnitVectors()
        {
            using var doc = JsonDocument.Parse(Views.PoseDatagram(Views.Direction(Front())));
            var root = doc.RootElement;
            Assert.Equal("GYROGLIDE", root.GetProperty("magic").GetString());
            Assert.Equal(1, root.GetProperty("version").GetInt32());
            Assert.Equal("pose", root.GetProperty("type").GetString());
            var forward = root.GetProperty("forward").EnumerateArray().Select(e => e.GetDouble()).ToArray();
            var up = root.GetProperty("up").EnumerateArray().Select(e => e.GetDouble()).ToArray();
            Near(new Vec3(0, 1, 0), new Vec3(forward[0], forward[1], forward[2]));
            Near(new Vec3(0, 0, 1), new Vec3(up[0], up[1], up[2]));
        }

        [Fact]
        public void DirectionsCompareWithinAThousandthOfADegree()
        {
            var a = Views.Direction(Front());
            Assert.True(Views.Same(a, Views.Direction(Turned(Front(), ry: 0.0002))));
            Assert.False(Views.Same(a, Views.Direction(Turned(Front(), ry: 0.01))));
            Assert.False(Views.Same(a, null));
        }
    }
}
