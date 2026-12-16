# 0007 – The `buttons` field carries one-shot view commands

- Status: accepted
- Date: 2026-12-16

## Context

Phase 2 of `plans/done/IPHONE_CONTROL_UX.md` adds a double tap that fits all.
"Fit all" is a command, not a speed, so it does not fit the six axes of
protocol v1 (ADR 0004). Since v0 the frame has carried a `buttons` integer
that nothing reads.

Frames travel over UDP: one can be lost, and the App sends frames
repeatedly. A command must therefore survive a lost frame and must not run
again for each repeated copy.

Alternatives considered:

- **A separate command message type.** Rejected: it brings a second
  format into the Bridge's validation and the plugin's parser for one bit
  of information.
- **Running the command on every frame whose bit is set.** Rejected: it
  runs the command once per copy, so loss protection by repetition would
  fit all three times.
- **A new protocol version.** Rejected: the change is additive. A v1
  receiver that ignores `buttons` still moves the view correctly; it only
  misses the command.

## Decision

`buttons` is a bitmask of one-shot view commands. A receiver runs a
command once, when its bit is set in a frame and was clear in the frame
before it. Bit 0 is fit all; every other bit is reserved, and a receiver
ignores bits it does not know. A sender asks for a command by sending
three frames with the bit set, in case one is lost, and then one frame
with it clear, so that the next request is a new edge. The App sends these
outside the stream, with neutral axes. The Bridge forwards `buttons`
unchanged. The protocol version stays 1.

## Consequences

- **The standard views of Phase 3.** These take further bits, with the
  same edge semantics and no format change.
- **One command per burst.** Two requests closer together than one frame
  merge into one. For a double tap, that is the intended behavior.
- **Losing all three frames** loses the command. The user taps again.
- **Tests.** The plugin's tests pin the edge detection and the refusal of
  malformed `buttons` values.
