# The AppKit monitor token did not prove event delivery

Run `zsh run-sink.zsh wait probe 'hold long'` from `spikes/shortcut`. The probe returned an AppKit token but logged no AppKit callbacks. Run again with `'probe appkit-loop'`. It logged Control down and up, and the modifier flags showed Fn set. Neither run demonstrated separate Fn edges through AppKit.

Keep an AppKit event loop in a diagnostic that uses global AppKit monitors. A passive monitor also cannot consume the Space used to lock recording.
