# 0008 – Rhino is driven by a RhinoCommon plugin on its own port

- Status: accepted
- Date: 2026-12-16

## Context

Rhino is the second CAD app Gyroglide steers, after FreeCAD. Two
questions had to be settled: what the Rhino receiver is built as, and how
the Bridge reaches it while the FreeCAD plugin keeps its port (55732).

For the receiver, the alternatives were a Rhino 8 Python 3 script — the
same shape as the FreeCAD module, a single file, tested with plain
`python3` — and a C# plugin against RhinoCommon. The script needs no
toolchain, but it runs only when the user starts it from the Script
Editor and cannot be installed the way Rhino users install extensions.
Rhino 9 has been released alongside Rhino 8 and runs .NET 10; Rhino 8 for
Mac runs .NET 8.

For routing, two UDP receivers cannot share one unicast port: only one of
them gets each datagram. The alternatives were one shared port (whichever
app starts its receiver first owns it, the other fails), an output choice
in the Bridge's menu, and a port per receiver with the Bridge sending to
all of them.

## Decision

We build the Rhino receiver as a C# RhinoCommon plugin (`rhino/`), one
`.rhp` for Rhino 8 and Rhino 9 for Mac, compiled for `net8.0` against the
Rhino 8 RhinoCommon package and using only APIs both versions have. It
loads at Rhino's startup and applies the speeds to the active viewport
from a UI-thread timer, the same split between the socket thread and the
UI thread as the FreeCAD plugin.

Each receiver has its own fixed port on `127.0.0.1`: 55732 for FreeCAD,
55733 for Rhino. The Bridge sends every frame to every receiver port. The
frame schema does not change, so the protocol stays at version 1.

The plugin is macOS only for now: the Bridge runs on macOS and sends to
the loopback address. A Windows receiver needs a way for frames to leave
the Mac and is a separate decision.

## Consequences

- Whichever CAD app runs its receiver moves; with both running, both
  move. An output choice in the Bridge is the fix if that turns out to
  matter.
- A third CAD app gets the next port and one more entry in the Bridge's
  port list (`ReceiverBroadcaster.receiverPorts`).
- The protocol now has four implementations: the App, the Bridge, the
  FreeCAD parser and the Rhino parser. A protocol change touches all four.
- The repository gains a .NET toolchain (`dotnet build`, `dotnet test`)
  and NuGet dependencies for the plugin and its tests.
- If Rhino 9 refuses the `net8.0` plugin, the project multi-targets
  `net8.0` and `net10.0` and ships one `.rhp` per Rhino version.
