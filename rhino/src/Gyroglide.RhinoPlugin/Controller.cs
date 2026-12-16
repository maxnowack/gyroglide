using System;
using System.Diagnostics;
using System.Net;
using System.Net.Sockets;
using System.Threading;
using System.Threading.Tasks;
using Gyroglide.Core;

namespace Gyroglide.RhinoPlugin
{
    /// <summary>
    /// Receives frames off the UI thread and applies the latest speeds to
    /// the active viewport from a UI-thread timer. Only the timer touches
    /// Rhino; the receive loop only parses and hands over under the lock.
    /// </summary>
    internal sealed class Controller
    {
        /// <summary>The Rhino receiver's fixed port (docs/ARCHITECTURE.md §"Bridge → CAD app receivers").</summary>
        public const int Port = 55733;

        private readonly object _lock = new();

        // Shared with the receive loop, guarded by _lock.
        private Velocity _velocity;
        private double? _lastFrameAt;
        private int _buttons;
        private bool _fitAllRequested;
        private string? _viewRequested;
        private IPEndPoint? _sender;
        private long _framesReceived;
        private long _framesRefused;

        // UI thread only.
        private UdpClient? _udp;
        private CancellationTokenSource? _cancel;
        private Eto.Forms.UITimer? _timer;
        private readonly NapGuard _napGuard = new();
        private readonly Snapper _snapper = new();
        private (CameraPose Start, CameraPose Target, double StartedAt)? _animation;
        private double? _lastTickAt;
        private string? _lastApplyError;
        private long _ticks;
        private long _applies;

        public bool IsRunning => _udp is not null;

        public string Start()
        {
            if (IsRunning)
                return "Gyroglide is already listening.";

            UdpClient udp;
            try
            {
                // Loopback only: the Bridge always sends to 127.0.0.1.
                udp = new UdpClient(new IPEndPoint(IPAddress.Loopback, Port));
            }
            catch (SocketException e)
            {
                return $"Gyroglide could not listen on port {Port}: {e.Message}";
            }

            lock (_lock)
            {
                _velocity = Velocity.Zero;
                _lastFrameAt = null;
                _buttons = 0;
                _fitAllRequested = false;
                _viewRequested = null;
                _sender = null;
            }
            _animation = null;
            _lastTickAt = null;
            _lastApplyError = null;
            _udp = udp;
            _cancel = new CancellationTokenSource();
            _ = ReceiveLoopAsync(udp, _cancel.Token);

            _timer = new Eto.Forms.UITimer { Interval = Timing.TickSeconds };
            _timer.Elapsed += OnTick;
            _timer.Start();

            return $"Gyroglide is listening on 127.0.0.1:{Port}.";
        }

        public string Stop()
        {
            if (!IsRunning)
                return "Gyroglide is stopped.";

            if (_timer is not null)
            {
                _timer.Stop();
                _timer.Elapsed -= OnTick;
                _timer.Dispose();
                _timer = null;
            }
            _napGuard.Release();

            // Cancel before closing: on macOS, closing a socket that a blocking
            // receive is waiting on hangs the caller, which here is Rhino's UI
            // thread. A cancelled asynchronous receive returns at once.
            _cancel?.Cancel();
            _cancel?.Dispose();
            _cancel = null;
            _udp?.Dispose();
            _udp = null;
            return "Gyroglide stopped.";
        }

        public string Status()
        {
            if (!IsRunning)
                return "Gyroglide is stopped";

            long received, refused;
            double? lastFrameAt;
            lock (_lock)
            {
                received = _framesReceived;
                refused = _framesRefused;
                lastFrameAt = _lastFrameAt;
            }

            var last = lastFrameAt is null ? "no frame yet" : $"last frame {Now() - lastFrameAt.Value:0.0} s ago";
            var error = _lastApplyError is null ? "" : $", last error: {_lastApplyError}";
            return $"Gyroglide is listening on 127.0.0.1:{Port} ({received} frames, {refused} refused, {last}, "
                + $"{_ticks} ticks, {_applies} moves{(_napGuard.IsHeld ? ", nap held off" : "")}{error})";
        }

        private async Task ReceiveLoopAsync(UdpClient udp, CancellationToken cancel)
        {
            while (true)
            {
                byte[] datagram;
                IPEndPoint sender;
                try
                {
                    // ConfigureAwait(false): parse on the thread pool, never on Rhino's UI thread.
                    var result = await udp.ReceiveAsync(cancel).ConfigureAwait(false);
                    datagram = result.Buffer;
                    sender = result.RemoteEndPoint;
                }
                catch (Exception e) when (e is OperationCanceledException or ObjectDisposedException)
                {
                    return;
                }
                catch (SocketException)
                {
                    if (cancel.IsCancellationRequested)
                        return;
                    continue;
                }

                var frame = Protocol.Parse(datagram);
                var now = Now();
                lock (_lock)
                {
                    if (frame is not { } f)
                    {
                        _framesRefused++;
                        continue;
                    }

                    _framesReceived++;
                    _velocity = Velocity.FromWire(f);
                    _lastFrameAt = now;
                    if (Protocol.Rose(_buttons, f.Buttons, Protocol.ButtonFitAll))
                        _fitAllRequested = true;
                    foreach (var (bit, name) in Views.Buttons)
                    {
                        if (Protocol.Rose(_buttons, f.Buttons, bit))
                            _viewRequested = name;
                    }
                    _buttons = f.Buttons;
                    _sender = sender;
                }
            }
        }

        private void OnTick(object? sender, EventArgs e)
        {
            _ticks++;
            var now = Now();
            var dt = Timing.Elapsed(_lastTickAt, now);
            _lastTickAt = now;

            Velocity velocity;
            double? lastFrameAt;
            bool fitAll;
            string? viewRequested;
            lock (_lock)
            {
                velocity = _velocity;
                lastFrameAt = _lastFrameAt;
                fitAll = _fitAllRequested;
                _fitAllRequested = false;
                viewRequested = _viewRequested;
                _viewRequested = null;
            }

            try
            {
                if (Timing.KeepsAwake(lastFrameAt, now))
                    _napGuard.Hold();
                else
                    _napGuard.Release();

                if (fitAll)
                {
                    _animation = null;
                    RhinoCamera.ZoomExtents();
                }

                if (viewRequested is not null && RhinoCamera.Current() is { } current)
                    StartAnimation(current, Views.CommandPose(current, viewRequested), now);

                if (Timing.IsStale(lastFrameAt, now) || velocity.IsZero || dt <= 0.0)
                {
                    // Only the end of the stream snaps: zero frames while the
                    // thumb still holds are a pause, not a release.
                    if (_snapper.IsMoving && Timing.IsStale(lastFrameAt, now)
                        && RhinoCamera.Current() is { } pose && _snapper.OnStop(pose) is { } snap)
                    {
                        StartAnimation(pose, snap.Target, now);
                        SendFeedback("snapped", snap.Name);
                    }
                    StepAnimation(now);
                    return;
                }

                _animation = null;
                RhinoCamera.Apply(velocity, dt);
                _applies++;
                _lastApplyError = null;
                if (RhinoCamera.Current() is { } moved)
                {
                    foreach (var (feedbackEvent, view) in _snapper.OnMove(moved))
                        SendFeedback(feedbackEvent, view);
                }
            }
            catch (Exception ex)
            {
                // A throw from a UI timer goes nowhere visible; keep it for Status.
                _lastApplyError = ex.Message;
            }
        }

        private void StartAnimation(CameraPose start, CameraPose target, double now)
        {
            _animation = (start, target, now);
            StepAnimation(now);
        }

        private void StepAnimation(double now)
        {
            if (_animation is not { } a)
                return;
            var t = (now - a.StartedAt) / Views.AnimationSeconds;
            if (t >= 1.0)
                _animation = null;
            RhinoCamera.Set(Views.Interpolate(a.Start, a.Target, Views.Ease(t)));
        }

        /// <summary>One feedback datagram back to the frames' sender, the Bridge; a loopback send does not block.</summary>
        private void SendFeedback(string feedbackEvent, string view)
        {
            IPEndPoint? sender;
            lock (_lock)
                sender = _sender;
            if (_udp is null || sender is null)
                return;
            try
            {
                var datagram = Views.FeedbackDatagram(feedbackEvent, view);
                _udp.Send(datagram, datagram.Length, sender);
            }
            catch (SocketException)
            {
                // The Bridge may be gone; feedback is best effort.
            }
        }

        private static double Now() => Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency;
    }
}
