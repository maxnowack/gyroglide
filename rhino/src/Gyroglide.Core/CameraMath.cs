using System;

namespace Gyroglide.Core
{
    public readonly record struct Vec3(double X, double Y, double Z)
    {
        public static Vec3 operator +(Vec3 a, Vec3 b) => new(a.X + b.X, a.Y + b.Y, a.Z + b.Z);
        public static Vec3 operator -(Vec3 a, Vec3 b) => new(a.X - b.X, a.Y - b.Y, a.Z - b.Z);
        public static Vec3 operator -(Vec3 a) => new(-a.X, -a.Y, -a.Z);
        public static Vec3 operator *(Vec3 a, double s) => new(a.X * s, a.Y * s, a.Z * s);

        public double Dot(Vec3 b) => X * b.X + Y * b.Y + Z * b.Z;
        public Vec3 Cross(Vec3 b) => new(Y * b.Z - Z * b.Y, Z * b.X - X * b.Z, X * b.Y - Y * b.X);
        public double Length => Math.Sqrt(Dot(this));
        public Vec3 Normalized => this * (1.0 / Length);

        /// <summary>This vector turned by <paramref name="degrees"/> about the unit <paramref name="axis"/>, right-handed.</summary>
        public Vec3 Rotated(Vec3 axis, double degrees)
        {
            var a = degrees * Math.PI / 180.0;
            var cos = Math.Cos(a);
            var sin = Math.Sin(a);
            return this * cos + axis.Cross(this) * sin + axis * (axis.Dot(this) * (1.0 - cos));
        }
    }

    /// <summary>
    /// A viewport camera as Rhino describes it: where it stands, what it
    /// looks at, which way is up on screen, and how much it sees — the
    /// visible height for a parallel camera, tan(half the vertical field of
    /// view) for a perspective one.
    /// </summary>
    public readonly record struct CameraPose(
        Vec3 Location, Vec3 Target, Vec3 Up, bool IsParallel, double ParallelHeight, double TanHalfFov);

    /// <summary>
    /// Integrates screen-space speeds into the camera with free rotation
    /// (docs/ARCHITECTURE.md §"Axis model", docs/adr/0006). The same model
    /// as the FreeCAD plugin's _integrate_camera_pose: the model turns, so
    /// the camera orbits the target the other way.
    /// </summary>
    public static class CameraMath
    {
        public const double MinDistance = 1e-6;

        public static CameraPose Integrate(CameraPose pose, Velocity v, double dt)
        {
            var target = pose.Target;
            var offset = pose.Location - target;
            var distance = offset.Length;
            if (distance < MinDistance || dt <= 0.0)
                return pose;

            var outward = offset * (1.0 / distance);
            var right = pose.Up.Cross(outward).Normalized;
            var up = outward.Cross(right);

            // Rotation: one turn about the combined axis, so the three speeds act at once.
            var axis = right * (v.Rx * dt) + up * (v.Ry * dt) + outward * (v.Rz * dt);
            var angle = axis.Length;
            if (angle > 1e-12)
            {
                var unit = axis * (1.0 / angle);
                offset = offset.Rotated(unit, -angle);
                up = up.Rotated(unit, -angle);
                outward = offset * (1.0 / distance);
                right = up.Cross(outward).Normalized;
                up = outward.Cross(right);
            }

            // Pan: the model moves by +v visible heights, so the camera moves by -v.
            var visible = pose.IsParallel ? pose.ParallelHeight : 2.0 * distance * pose.TanHalfFov;
            var shift = right * (-v.X * visible * dt) + up * (-v.Y * visible * dt);
            target += shift;

            // Zoom: positive z brings the model closer.
            var factor = Math.Exp(-v.Z * dt);
            var height = pose.ParallelHeight;
            if (pose.IsParallel)
                height = Math.Max(height * factor, MinDistance);
            else
                distance = Math.Max(distance * factor, MinDistance);

            return pose with
            {
                Location = target + outward * distance,
                Target = target,
                Up = up,
                ParallelHeight = height,
            };
        }
    }
}
