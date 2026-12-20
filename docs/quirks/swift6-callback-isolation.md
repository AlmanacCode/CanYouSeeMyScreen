# A framework callback can inherit the wrong actor

Tested on macOS 27 with Swift 6.0.2 and SDK 15.1. A clean build crashed
with SIGTRAP in dispatch_assert_queue during display enumeration. The demo
also crashed on the first Metal ink presentation. Both traces passed through
swift_task_checkIsolatedSwift.

Reproduce by removing the explicit @Sendable from the shareable content
completion or ink presentation handler and running capture or --demo.
The enclosing method runs on the main actor. These callbacks run on a
framework queue. Mark the closure itself @Sendable, pass values to the
owning queue and keep UI work on the main actor. Marking just the stored
reporting function @Sendable did not fix the crash.
