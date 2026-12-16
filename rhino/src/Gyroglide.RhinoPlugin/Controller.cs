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
        private long _framesReceived;
        private long _framesRefused;

        // UI thread only.
        private UdpClient? _udp;
        private CancellationTokenSource? _cancel;
        private Eto.Forms.UITimer? _timer;
        private readonly NapGuard _napGuard = new();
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
            }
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
                try
                {
                    // ConfigureAwait(false): parse on the thread pool, never on Rhino's UI thread.
                    datagram = (await udp.ReceiveAsync(cancel).ConfigureAwait(false)).Buffer;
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
                    _buttons = f.Buttons;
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
            lock (_lock)
            {
                velocity = _velocity;
                lastFrameAt = _lastFrameAt;
                fitAll = _fitAllRequested;
                _fitAllRequested = false;
            }

            try
            {
                if (Timing.KeepsAwake(lastFrameAt, now))
                    _napGuard.Hold();
                else
                    _napGuard.Release();

                if (fitAll)
                    RhinoCamera.ZoomExtents();

                if (Timing.IsStale(lastFrameAt, now) || velocity.IsZero || dt <= 0.0)
                    return;

                RhinoCamera.Apply(velocity, dt);
                _applies++;
                _lastApplyError = null;
            }
            catch (Exception ex)
            {
                // A throw from a UI timer goes nowhere visible; keep it for Status.
                _lastApplyError = ex.Message;
            }
        }

        private static double Now() => Stopwatch.GetTimestamp() / (double)Stopwatch.Frequency;
    }
}
