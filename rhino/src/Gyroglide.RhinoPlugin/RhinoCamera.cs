using Gyroglide.Core;
using Rhino;
using Rhino.Display;
using Rhino.DocObjects;
using Rhino.Geometry;

namespace Gyroglide.RhinoPlugin
{
    /// <summary>
    /// The only place that reads or writes Rhino's camera. Called from the
    /// UI thread only.
    /// </summary>
    internal static class RhinoCamera
    {
        public static void Apply(Velocity velocity, double dt)
        {
            var view = RhinoDoc.ActiveDoc?.Views.ActiveView;
            if (view is null)
                return;

            var viewport = view.ActiveViewport;
            var before = Read(viewport);
            var after = CameraMath.Integrate(before, velocity, dt);
            Write(viewport, before, after);
            view.Redraw();
        }

        /// <summary>The active viewport's camera, or null without one.</summary>
        public static CameraPose? Current()
        {
            var viewport = RhinoDoc.ActiveDoc?.Views.ActiveView?.ActiveViewport;
            return viewport is null ? null : Read(viewport);
        }

        /// <summary>Turns the active viewport's camera to a pose that keeps its zoom.</summary>
        public static void Set(CameraPose pose)
        {
            var view = RhinoDoc.ActiveDoc?.Views.ActiveView;
            if (view is null)
                return;

            var viewport = view.ActiveViewport;
            Write(viewport, Read(viewport), pose);
            view.Redraw();
        }

        public static void ZoomExtents()
        {
            var view = RhinoDoc.ActiveDoc?.Views.ActiveView;
            if (view is null)
                return;

            view.ActiveViewport.ZoomExtents();
            view.Redraw();
        }

        private static CameraPose Read(RhinoViewport viewport)
        {
            viewport.GetFrustum(out _, out _, out var bottom, out var top, out var near, out _);
            var height = top - bottom;
            return new CameraPose(
                ToVec(viewport.CameraLocation),
                ToVec(viewport.CameraTarget),
                ToVec(viewport.CameraUp).Normalized,
                viewport.IsParallelProjection,
                ParallelHeight: height,
                TanHalfFov: near > 0.0 ? height / (2.0 * near) : 0.0);
        }

        private static void Write(RhinoViewport viewport, CameraPose before, CameraPose after)
        {
            var projection = new ViewportInfo(viewport);
            projection.SetCameraLocation(ToPoint(after.Location));
            projection.SetCameraDirection(ToVector(after.Target - after.Location));
            projection.SetCameraUp(ToVector(after.Up));

            if (after.IsParallel && after.ParallelHeight != before.ParallelHeight)
            {
                projection.GetFrustum(out var left, out var right, out var bottom, out var top, out var near, out var far);
                var scale = after.ParallelHeight / (top - bottom);
                projection.SetFrustum(left * scale, right * scale, bottom * scale, top * scale, near, far);
            }

            viewport.SetViewProjection(projection, updateTargetLocation: false);
            viewport.SetCameraTarget(ToPoint(after.Target), updateCameraLocation: false);
        }

        private static Vec3 ToVec(Point3d p) => new(p.X, p.Y, p.Z);

        private static Vec3 ToVec(Vector3d v) => new(v.X, v.Y, v.Z);

        private static Point3d ToPoint(Vec3 v) => new(v.X, v.Y, v.Z);

        private static Vector3d ToVector(Vec3 v) => new(v.X, v.Y, v.Z);
    }
}
