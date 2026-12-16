using System;
using System.Collections.Generic;
using System.Text;

namespace Gyroglide.Core
{
    /// <summary>
    /// Standard views, the level horizon and snapping
    /// (docs/adr/0007-the-buttons-field-carries-one-shot-view-commands.md,
    /// docs/adr/0009-receivers-report-view-feedback-back-through-the-bridge.md).
    /// The same model as the FreeCAD plugin's _view_command_pose and
    /// _snapped_pose: a view turns the camera about its target and keeps
    /// the distance and the zoom.
    /// </summary>
    public static class Views
    {
        public const double SnapConeDegrees = 6.0;
        public const double AnimationSeconds = 0.25;

        private static readonly double S3 = 1.0 / Math.Sqrt(3.0);
        private static readonly double S6 = 1.0 / Math.Sqrt(6.0);

        /// <summary>Each standard view in Rhino's Z-up world: the view direction (camera to model) and screen up.</summary>
        public static readonly IReadOnlyDictionary<string, (Vec3 Forward, Vec3 Up)> Standard =
            new Dictionary<string, (Vec3, Vec3)>
            {
                ["front"] = (new Vec3(0, 1, 0), new Vec3(0, 0, 1)),
                ["back"] = (new Vec3(0, -1, 0), new Vec3(0, 0, 1)),
                ["left"] = (new Vec3(1, 0, 0), new Vec3(0, 0, 1)),
                ["right"] = (new Vec3(-1, 0, 0), new Vec3(0, 0, 1)),
                ["top"] = (new Vec3(0, 0, -1), new Vec3(0, 1, 0)),
                ["bottom"] = (new Vec3(0, 0, 1), new Vec3(0, -1, 0)),
                ["isometric"] = (new Vec3(-S3, S3, -S3), new Vec3(-S6, S6, 2 * S6)),
            };

        /// <summary>The `buttons` bit of each view command, bits 1 to 8, in that order.</summary>
        public static readonly IReadOnlyList<(int Bit, string Name)> Buttons = new[]
        {
            (1 << 1, "front"), (1 << 2, "back"), (1 << 3, "left"), (1 << 4, "right"),
            (1 << 5, "top"), (1 << 6, "bottom"), (1 << 7, "isometric"), (1 << 8, "level"),
        };

        private static readonly Vec3 WorldUp = new(0, 0, 1);

        private static readonly Vec3[] WorldAxes =
        {
            new(1, 0, 0), new(-1, 0, 0), new(0, 1, 0), new(0, -1, 0), new(0, 0, 1), new(0, 0, -1),
        };

        private static readonly (string Name, Vec3 Direction)[] SnapDirections = BuildSnapDirections();

        private static (string, Vec3)[] BuildSnapDirections()
        {
            var list = new List<(string, Vec3)>();
            foreach (var (name, view) in Standard)
            {
                if (name != "isometric")
                    list.Add((name, view.Forward));
            }
            foreach (var x in new[] { -S3, S3 })
            {
                foreach (var y in new[] { -S3, S3 })
                {
                    foreach (var z in new[] { -S3, S3 })
                        list.Add(("isometric", new Vec3(x, y, z)));
                }
            }
            return list.ToArray();
        }

        /// <summary>The pose a view command turns to: a standard view, or "level" for the level horizon.</summary>
        public static CameraPose CommandPose(CameraPose pose, string name)
        {
            if (name == "level")
            {
                var forward = Forward(pose);
                return Oriented(pose, forward, LevelUp(forward, pose.Up));
            }
            var view = Standard[name];
            return Oriented(pose, view.Forward, view.Up);
        }

        /// <summary>The name of the snap view whose cone holds the view direction, or null.</summary>
        public static string? SnapCandidate(CameraPose pose, double coneDegrees = SnapConeDegrees) =>
            Nearest(pose, coneDegrees)?.Name;

        /// <summary>The pose exactly on the nearest snap view, up on the nearest world axis; null outside every cone.</summary>
        public static CameraPose? Snapped(CameraPose pose, double coneDegrees = SnapConeDegrees)
        {
            if (Nearest(pose, coneDegrees) is not { } found)
                return null;
            return Oriented(pose, found.Direction, NearestAxisUp(found.Direction, pose.Up));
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

        /// <summary>One feedback datagram: {"magic":"GYROGLIDE","version":1,"type":"feedback","event":…,"view":…}.</summary>
        public static byte[] FeedbackDatagram(string feedbackEvent, string view) => Encoding.UTF8.GetBytes(
            $"{{\"magic\":\"GYROGLIDE\",\"version\":{Protocol.Version},\"type\":\"feedback\",\"event\":\"{feedbackEvent}\",\"view\":\"{view}\"}}");

        private static Vec3 Forward(CameraPose pose) => (pose.Target - pose.Location).Normalized;

        private static (string Name, Vec3 Direction)? Nearest(CameraPose pose, double coneDegrees)
        {
            var forward = Forward(pose);
            var limit = Math.Cos(coneDegrees * Math.PI / 180.0);
            (string, Vec3)? best = null;
            var bestDot = limit;
            foreach (var (name, direction) in SnapDirections)
            {
                var d = forward.Dot(direction);
                if (d >= bestDot)
                {
                    best = (name, direction);
                    bestDot = d;
                }
            }
            return best;
        }

        private static Vec3 NearestAxisUp(Vec3 forward, Vec3 up)
        {
            var best = up;
            var bestDot = double.NegativeInfinity;
            foreach (var axis in WorldAxes)
            {
                var projected = axis - forward * axis.Dot(forward);
                if (projected.Length < 1e-6)
                    continue;
                projected = projected.Normalized;
                var d = projected.Dot(up);
                if (d > bestDot)
                {
                    best = projected;
                    bestDot = d;
                }
            }
            return best;
        }

        private static Vec3 LevelUp(Vec3 forward, Vec3 up)
        {
            var projected = WorldUp - forward * WorldUp.Dot(forward);
            // Looking straight up or down there is no horizon; square it to an axis.
            return projected.Length < 1e-3 ? NearestAxisUp(forward, up) : projected.Normalized;
        }

        private static CameraPose Oriented(CameraPose pose, Vec3 forward, Vec3 up)
        {
            var distance = Math.Max((pose.Target - pose.Location).Length, CameraMath.MinDistance);
            forward = forward.Normalized;
            up = (up - forward * up.Dot(forward)).Normalized;
            return pose with { Location = pose.Target - forward * distance, Up = up };
        }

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

    /// <summary>
    /// The snapping decisions of one stream: a detent when the view enters a
    /// snap cone mid-stream, an exit when it leaves one, a snap when the
    /// stream ends inside one. A stream that starts inside a cone reports
    /// nothing until it leaves it.
    /// </summary>
    public sealed class Snapper
    {
        private bool _moving;
        private string? _detent;

        /// <summary>True between the first move of a stream and its stop.</summary>
        public bool IsMoving => _moving;

        /// <summary>After each move: the feedback to report, as (event, view), in order.</summary>
        public IReadOnlyList<(string Event, string View)> OnMove(CameraPose pose)
        {
            var name = Views.SnapCandidate(pose);
            var reports = new List<(string, string)>();
            if (!_moving)
            {
                _moving = true;
            }
            else if (name != _detent)
            {
                if (_detent is not null)
                    reports.Add(("exit", _detent));
                if (name is not null)
                    reports.Add(("detent", name));
            }
            _detent = name;
            return reports;
        }

        /// <summary>When the stream ends (no frame for Timing.StaleSeconds, not a held, still phone): the pose to snap to and its view, or null.</summary>
        public (CameraPose Target, string Name)? OnStop(CameraPose pose)
        {
            if (!_moving)
                return null;
            _moving = false;
            var name = _detent;
            _detent = null;
            if (name is null || Views.Snapped(pose) is not { } target)
                return null;
            return (target, name);
        }
    }
}
