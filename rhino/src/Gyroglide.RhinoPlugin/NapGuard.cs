using System;
using System.Runtime.InteropServices;

namespace Gyroglide.RhinoPlugin
{
    /// <summary>
    /// Keeps macOS from napping Rhino while a stream runs. Once no Rhino
    /// window is visible, App Nap throttles its timers to about 10 per
    /// second, and the time beyond the tick cap is lost, so the view turns
    /// a fraction as far (rhino/AGENTS.md §"Rhino's UI thread"). An
    /// <c>NSProcessInfo</c> activity that is user-initiated and
    /// latency-critical keeps the tick at its interval; user-initiated alone
    /// was measured at about 43 per second. Called through the Objective-C
    /// runtime so the plugin stays one file. UI thread only.
    /// </summary>
    internal sealed class NapGuard
    {
        private const string ObjC = "/usr/lib/libobjc.A.dylib";

        // NSActivityUserInitiatedAllowingIdleSystemSleep | NSActivityLatencyCritical:
        // the display and the Mac may still sleep; only the nap is held off.
        private const ulong Options = 0x00FFFFFFUL | 0xFF00000000UL;

        private IntPtr _activity;

        public bool IsHeld => _activity != IntPtr.Zero;

        public void Hold()
        {
            if (IsHeld || !OperatingSystem.IsMacOS())
                return;

            var reason = Send(Class("NSString"), Selector("stringWithUTF8String:"), "Gyroglide is steering the view");
            var activity = Send(ProcessInfo(), Selector("beginActivityWithOptions:reason:"), Options, reason);
            // The token comes back autoreleased; the activity lasts as long as it does.
            _activity = Send(activity, Selector("retain"));
        }

        public void Release()
        {
            if (!IsHeld)
                return;

            SendVoid(ProcessInfo(), Selector("endActivity:"), _activity);
            _ = Send(_activity, Selector("release"));
            _activity = IntPtr.Zero;
        }

        private static IntPtr ProcessInfo() => Send(Class("NSProcessInfo"), Selector("processInfo"));

        private static IntPtr Class(string name) => objc_getClass(name);

        private static IntPtr Selector(string name) => sel_registerName(name);

        [DllImport(ObjC)]
        private static extern IntPtr objc_getClass([MarshalAs(UnmanagedType.LPUTF8Str)] string name);

        [DllImport(ObjC)]
        private static extern IntPtr sel_registerName([MarshalAs(UnmanagedType.LPUTF8Str)] string name);

        [DllImport(ObjC, EntryPoint = "objc_msgSend")]
        private static extern IntPtr Send(IntPtr receiver, IntPtr selector);

        [DllImport(ObjC, EntryPoint = "objc_msgSend")]
        private static extern IntPtr Send(IntPtr receiver, IntPtr selector, [MarshalAs(UnmanagedType.LPUTF8Str)] string text);

        [DllImport(ObjC, EntryPoint = "objc_msgSend")]
        private static extern IntPtr Send(IntPtr receiver, IntPtr selector, ulong options, IntPtr reason);

        [DllImport(ObjC, EntryPoint = "objc_msgSend")]
        private static extern void SendVoid(IntPtr receiver, IntPtr selector, IntPtr argument);
    }
}
