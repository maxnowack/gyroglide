using System;
using System.Globalization;
using System.Text;
using System.Text.Json;

namespace Gyroglide.Core
{
    /// <summary>
    /// What the plugin does to the view besides integrating speeds: turn onto
    /// an orientation it is given (`orient`), and report which way the
    /// camera looks (`pose`). Standard views, level and snapping are the
    /// Bridge's (docs/adr/0010-receivers-stay-thin-and-the-bridge-owns-view-logic.md).
    /// An orientation turns the camera about its target and keeps the
    /// distance and the zoom, as the FreeCAD plugin's _oriented_pose does.
    /// </summary>
    public static class Views
    {
        public const double AnimationSeconds = 0.25;
        /// <summary>A changed camera direction is reported at most this often, s.</summary>
        public const double PoseReportSeconds = 0.033;
        /// <summary>How far an `orient` vector may be from unit length and from a right angle.</summary>
        public const double Tolerance = 1e-3;

        private static readonly JsonDocumentOptions Options = new() { MaxDepth = 4 };

        /// <summary>
        /// The forward and up of a v1 `orient` datagram, or null unless both
        /// are three finite numbers of unit length and at right angles.
        /// </summary>
        public static (Vec3 Forward, Vec3 Up)? ParseOrient(ReadOnlySpan<byte> datagram)
        {
            try
            {
                using var doc = JsonDocument.Parse(datagram.ToArray(), Options);
                var root = doc.RootElement;
                if (root.ValueKind != JsonValueKind.Object
                    || !Is(root, "type", "orient") || !Is(root, "magic", "GYROGLIDE")
                    || !root.TryGetProperty("version", out var version)
                    || version.ValueKind != JsonValueKind.Number
                    || !version.TryGetDouble(out var v) || v != Protocol.Version)
                    return null;
                if (Vector(root, "forward") is not { } forward || Vector(root, "up") is not { } up)
                    return null;
                if (Math.Abs(forward.Dot(up)) > Tolerance)
                    return null;
                return (forward, up);
            }
            catch (JsonException)
            {
                return null;
            }
        }

        private static bool Is(JsonElement root, string name, string expected) =>
            root.TryGetProperty(name, out var value) && value.ValueKind == JsonValueKind.String
            && value.GetString() == expected;

        private static Vec3? Vector(JsonElement root, string name)
        {
            if (!root.TryGetProperty(name, out var value) || value.ValueKind != JsonValueKind.Array
                || value.GetArrayLength() != 3)
                return null;
            var c = new double[3];
            for (var i = 0; i < 3; i++)
            {
                var item = value[i];
                if (item.ValueKind != JsonValueKind.Number || !item.TryGetDouble(out c[i]) || !double.IsFinite(c[i]))
                    return null;
            }
            var vector = new Vec3(c[0], c[1], c[2]);
            return Math.Abs(vector.Length - 1.0) > Tolerance ? null : vector;
        }

        /// <summary>The camera's direction: unit forward and an up at right angles to it.</summary>
        public static (Vec3 Forward, Vec3 Up) Direction(CameraPose pose)
        {
            var forward = Forward(pose);
            return (forward, (pose.Up - forward * pose.Up.Dot(forward)).Normalized);
        }

        /// <summary>Whether two directions differ by less than about 0.001°.</summary>
        public static bool Same((Vec3 Forward, Vec3 Up)? a, (Vec3 Forward, Vec3 Up)? b)
        {
            if (a is not { } x || b is not { } y)
                return false;
            var limit = Math.Cos(0.001 * Math.PI / 180.0);
            return x.Forward.Dot(y.Forward) >= limit && x.Up.Dot(y.Up) >= limit;
        }

        /// <summary>One pose datagram: {"magic":"GYROGLIDE","version":1,"type":"pose","forward":[…],"up":[…]}.</summary>
        public static byte[] PoseDatagram((Vec3 Forward, Vec3 Up) direction)
        {
            static string Format(Vec3 v) => string.Create(
                CultureInfo.InvariantCulture, $"[{Math.Round(v.X, 6)},{Math.Round(v.Y, 6)},{Math.Round(v.Z, 6)}]");
            return Encoding.UTF8.GetBytes(
                $"{{\"magic\":\"GYROGLIDE\",\"version\":{Protocol.Version},\"type\":\"pose\","
                + $"\"forward\":{Format(direction.Forward)},\"up\":{Format(direction.Up)}}}");
        }

        /// <summary>The pose turned about its target to look along forward with up, at the same distance and zoom.</summary>
        public static CameraPose Oriented(CameraPose pose, Vec3 forward, Vec3 up)
        {
            var distance = Math.Max((pose.Target - pose.Location).Length, CameraMath.MinDistance);
            forward = forward.Normalized;
            up = (up - forward * up.Dot(forward)).Normalized;
            return pose with { Location = pose.Target - forward * distance, Up = up };
        }

        /// <summary>A pose part of the way from start to target, turning about the shared target.</summary>
        public static CameraPose Interpolate(CameraPose start, CameraPose target, double t)
        {
            if (t >= 1.0)
                return target;
            var q = Quat.Slerp(Quat.Of(start), Quat.Of(target), t);
            var forward = q.Rotate(new Vec3(0, 0, -1));
            var distance = (start.Target - start.Location).Length;
            return start with { Location = start.Target - forward * distance, Up = q.Rotate(new Vec3(0, 1, 0)) };
        }

        /// <summary>Ease-out: fast start, gentle arrival.</summary>
        public static double Ease(double t)
        {
            t = Math.Clamp(t, 0.0, 1.0);
            return 1.0 - Math.Pow(1.0 - t, 3);
        }

        private static Vec3 Forward(CameraPose pose) => (pose.Target - pose.Location).Normalized;

        /// <summary>A unit quaternion for the camera's frame: local X right, Y up, Z toward the viewer.</summary>
        private readonly record struct Quat(double X, double Y, double Z, double W)
        {
            public static Quat Of(CameraPose pose)
            {
                var back = (pose.Location - pose.Target).Normalized;
                var right = pose.Up.Cross(back).Normalized;
                var up = back.Cross(right);
                return FromBasis(right, up, back);
            }

            private static Quat FromBasis(Vec3 x, Vec3 y, Vec3 z)
            {
                double m00 = x.X, m01 = y.X, m02 = z.X;
                double m10 = x.Y, m11 = y.Y, m12 = z.Y;
                double m20 = x.Z, m21 = y.Z, m22 = z.Z;
                var trace = m00 + m11 + m22;
                Quat q;
                if (trace > 0.0)
                {
                    var s = Math.Sqrt(trace + 1.0) * 2.0;
                    q = new((m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s, 0.25 * s);
                }
                else if (m00 > m11 && m00 > m22)
                {
                    var s = Math.Sqrt(1.0 + m00 - m11 - m22) * 2.0;
                    q = new(0.25 * s, (m01 + m10) / s, (m02 + m20) / s, (m21 - m12) / s);
                }
                else if (m11 > m22)
                {
                    var s = Math.Sqrt(1.0 + m11 - m00 - m22) * 2.0;
                    q = new((m01 + m10) / s, 0.25 * s, (m12 + m21) / s, (m02 - m20) / s);
                }
                else
                {
                    var s = Math.Sqrt(1.0 + m22 - m00 - m11) * 2.0;
                    q = new((m02 + m20) / s, (m12 + m21) / s, 0.25 * s, (m10 - m01) / s);
                }
                return q.Normalized();
            }

            public static Quat Slerp(Quat a, Quat b, double t)
            {
                var d = a.X * b.X + a.Y * b.Y + a.Z * b.Z + a.W * b.W;
                if (d < 0.0)
                {
                    b = new(-b.X, -b.Y, -b.Z, -b.W);
                    d = -d;
                }
                if (d > 0.9995)
                    return new Quat(a.X + (b.X - a.X) * t, a.Y + (b.Y - a.Y) * t, a.Z + (b.Z - a.Z) * t, a.W + (b.W - a.W) * t).Normalized();
                var theta = Math.Acos(Math.Clamp(d, -1.0, 1.0));
                var sa = Math.Sin((1.0 - t) * theta) / Math.Sin(theta);
                var sb = Math.Sin(t * theta) / Math.Sin(theta);
                return new(a.X * sa + b.X * sb, a.Y * sa + b.Y * sb, a.Z * sa + b.Z * sb, a.W * sa + b.W * sb);
            }

            public Vec3 Rotate(Vec3 v)
            {
                var u = new Vec3(X, Y, Z);
                var t = u.Cross(v) * 2.0;
                return v + t * W + u.Cross(t);
            }

            private Quat Normalized()
            {
                var n = Math.Sqrt(X * X + Y * Y + Z * Z + W * W);
                return new(X / n, Y / n, Z / n, W / n);
            }
        }
    }
}
