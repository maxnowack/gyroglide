using System;
using System.Text.Json;

namespace Gyroglide.Core
{
    /// <summary>One frame's wire values: speeds in counts, and the buttons bitmask.</summary>
    public readonly record struct WireFrame(double Rx, double Ry, double Rz, double X, double Y, double Z, int Buttons);

    /// <summary>
    /// The receiver side of the Gyroglide Motion Protocol v1
    /// (docs/ARCHITECTURE.md §"Contracts"). Only numbers are taken from a
    /// datagram; nothing in it is evaluated, opened or looked up.
    /// </summary>
    public static class Protocol
    {
        public const int Version = 1;
        public const double AxisLimit = 350.0;
        public const int ButtonFitAll = 1 << 0;

        public const double DegreesPerSecondPerCount = 2.0;
        public const double HeightsPerSecondPerCount = 0.01;
        public const double EFoldsPerSecondPerCount = 0.01;

        private static readonly JsonDocumentOptions Options = new() { MaxDepth = 4 };

        /// <summary>
        /// The frame in a v1 datagram, or null. A JSON object that names a
        /// version other than 1 is refused: a v0 frame carries absolute
        /// angles, which read as speeds would spin the view. Missing axes
        /// read as 0; axes are clamped to ±350.
        /// </summary>
        public static WireFrame? Parse(ReadOnlySpan<byte> datagram)
        {
            try
            {
                using var doc = JsonDocument.Parse(datagram.ToArray(), Options);
                var root = doc.RootElement;
                if (root.ValueKind != JsonValueKind.Object)
                    return null;

                if (root.TryGetProperty("version", out var version)
                    && !(version.ValueKind == JsonValueKind.Number
                         && version.TryGetDouble(out var v)
                         && v == Version))
                    return null;

                double? Axis(string name)
                {
                    if (!root.TryGetProperty(name, out var value))
                        return 0.0;
                    if (value.ValueKind != JsonValueKind.Number || !value.TryGetDouble(out var d) || !double.IsFinite(d))
                        return null;
                    return Math.Clamp(d, -AxisLimit, AxisLimit);
                }

                var rx = Axis("rx");
                var ry = Axis("ry");
                var rz = Axis("rz");
                var x = Axis("x");
                var y = Axis("y");
                var z = Axis("z");
                if (rx is null || ry is null || rz is null || x is null || y is null || z is null)
                    return null;

                return new WireFrame(rx.Value, ry.Value, rz.Value, x.Value, y.Value, z.Value, Buttons(root));
            }
            catch (JsonException)
            {
                return null;
            }
        }

        /// <summary>The buttons bitmask; 0 when missing or not a non-negative integer.</summary>
        private static int Buttons(JsonElement root)
        {
            if (!root.TryGetProperty("buttons", out var value)
                || value.ValueKind != JsonValueKind.Number
                || !value.TryGetInt32(out var buttons)
                || buttons < 0)
                return 0;
            return buttons;
        }

        /// <summary>True when <paramref name="bit"/> is set now and was not before.</summary>
        public static bool Rose(int previous, int current, int bit) =>
            (current & bit) != 0 && (previous & bit) == 0;
    }

    /// <summary>
    /// Speeds in physical units: degrees per second about the screen's
    /// right, up and toward-viewer axes, visible heights per second right
    /// and up, and zoom-in e-folds per second.
    /// </summary>
    public readonly record struct Velocity(double Rx, double Ry, double Rz, double X, double Y, double Z)
    {
        public static readonly Velocity Zero = default;

        public static Velocity FromWire(WireFrame w) => new(
            w.Rx * Protocol.DegreesPerSecondPerCount,
            w.Ry * Protocol.DegreesPerSecondPerCount,
            w.Rz * Protocol.DegreesPerSecondPerCount,
            w.X * Protocol.HeightsPerSecondPerCount,
            w.Y * Protocol.HeightsPerSecondPerCount,
            w.Z * Protocol.EFoldsPerSecondPerCount);

        public bool IsZero => Rx == 0 && Ry == 0 && Rz == 0 && X == 0 && Y == 0 && Z == 0;
    }

    /// <summary>The receiver's clock rules, in seconds.</summary>
    public static class Timing
    {
        /// <summary>A stream silent for longer than this counts as stopped.</summary>
        public const double StaleSeconds = 0.15;

        /// <summary>The UI timer's interval.</summary>
        public const double TickSeconds = 0.016;

        /// <summary>A late tick never moves the view by more than this much time.</summary>
        public const double MaxTickSeconds = 0.05;

        /// <summary>
        /// How long after the last frame the receiver keeps macOS from
        /// napping it: long enough that a short gap in the stream does not
        /// end and restart the activity, short enough that an idle CAD app
        /// naps again soon (rhino/AGENTS.md §"Rhino's UI thread").
        /// </summary>
        public const double AwakeSeconds = 2.0;

        public static bool IsStale(double? lastFrameAt, double now) =>
            lastFrameAt is null || now - lastFrameAt.Value > StaleSeconds;

        public static bool KeepsAwake(double? lastFrameAt, double now) =>
            lastFrameAt is not null && now - lastFrameAt.Value <= AwakeSeconds;

        public static double Elapsed(double? lastTickAt, double now) =>
            lastTickAt is null ? TickSeconds : Math.Clamp(now - lastTickAt.Value, 0.0, MaxTickSeconds);
    }
}
