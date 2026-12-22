# Shortcut audit

## A release must describe the same keyboard state as the press

The old monitor combined a keyboard event from one source with flags
from another. A poll could end a recording despite no key-up event. The
earlier clock issue is documented in [input clock](../quirks/input-clock.md).

The monitor now uses Dispatch uptime in nanoseconds for keyboard callbacks,
clicks, movement, delayed decisions and polls. It matches modifier changes
to the event source state ID of the active hold. Only shortcut modifiers
can update the grip. Only a new Function key edge can arm Wispr, and the
warm and down events share one timestamp when Function comes last.

A hardware poll can infer release only for a hardware grip after observing
the complete chord, including any bound letter. A partial snapshot cannot
claim ownership. A private event source must supply its own releases. A
keyboard tap interruption seals the partial take through the host rather
than waiting indefinitely for an edge that may have been lost.

The SDK describes the state ID field in CoreGraphics CGEventTypes.h.
In a local Swift check, two private CGEventSource instances returned
distinct IDs on their CGEvents. The private creation constant (-1) is
not the ID on those events.

## Timings

- The existing 300 ms provisional hold separates taps from recordings.
  Only another shortcut during that hold can implicitly cancel. Escape
  remains an explicit cancel. The independent one-second cutoff is gone.
- A partial release can recover during the same 300 ms interval. Releasing
  everything commits the first release time immediately. Space locks even
  during a provisional hold. Once locked, normal typing passes through.
- A 100 ms health poll is a backup for missed releases. A delivered
  release uses the event path without waiting for this poll.
- The left drag now gets the same shortcut modifier removal as the click.

## Evidence and limits

Ran scripts/test.sh with 118 tests passing. The replay starts with Function,
adds Control at 788 ms, locks at 9324 ms and stops at 21050 ms. Other checks
cover opposite orders, partial releases, control-only typing, held Space,
20,000 randomized sequences and separate private event sources. The latter
constructs CGEvents in-process without posting them to the desktop.

These checks prove input decisions. They do not prove physical keyboard
delivery, the state ID assigned by every remapper, native context menus,
Wispr ownership or the final editor contents. The original log did not
distinguish polling from input when the first key lifted. The monitor
now includes that distinction without recording typed text. A sender
that disappears mid-hold without any release cannot be inferred from
physical keyboard state. Escape remains available.
