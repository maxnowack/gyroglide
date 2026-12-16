using Rhino;
using Rhino.Commands;
using Rhino.Input;
using Rhino.Input.Custom;

namespace Gyroglide.RhinoPlugin
{
    /// <summary>`Gyroglide`: shows the status; the options start and stop the receiver.</summary>
    public sealed class GyroglideCommand : Command
    {
        public override string EnglishName => "Gyroglide";

        protected override Result RunCommand(RhinoDoc doc, RunMode mode)
        {
            var controller = GyroglidePlugIn.Instance?.Controller;
            if (controller is null)
                return Result.Failure;

            var get = new GetOption();
            get.SetCommandPrompt(controller.Status());
            get.AcceptNothing(true);
            var start = get.AddOption("Start");
            var stop = get.AddOption("Stop");

            if (get.Get() == GetResult.Option)
            {
                var chosen = get.OptionIndex();
                if (chosen == start)
                    RhinoApp.WriteLine(controller.Start());
                else if (chosen == stop)
                    RhinoApp.WriteLine(controller.Stop());
            }
            else if (get.CommandResult() != Result.Success)
            {
                return get.CommandResult();
            }

            RhinoApp.WriteLine(controller.Status());
            return Result.Success;
        }
    }
}
