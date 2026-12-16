using System.Runtime.InteropServices;
using Rhino;
using Rhino.PlugIns;

// Rhino identifies a plugin by this GUID; it never changes.
[assembly: Guid("CC67DA59-94F1-40D5-A62E-B78D9FDA14D8")]
[assembly: PlugInDescription(DescriptionType.Organization, "Gyroglide")]

namespace Gyroglide.RhinoPlugin
{
    /// <summary>
    /// Loads with Rhino and starts listening for the Bridge, so the iPhone
    /// steers the active viewport without a click.
    /// </summary>
    public sealed class GyroglidePlugIn : PlugIn
    {
        public GyroglidePlugIn()
        {
            Instance = this;
        }

        public static GyroglidePlugIn? Instance { get; private set; }

        internal Controller Controller { get; } = new();

        public override PlugInLoadTime LoadTime => PlugInLoadTime.AtStartup;

        protected override LoadReturnCode OnLoad(ref string errorMessage)
        {
            RhinoApp.WriteLine(Controller.Start());
            return LoadReturnCode.Success;
        }

        protected override void OnShutdown()
        {
            Controller.Stop();
        }
    }
}
