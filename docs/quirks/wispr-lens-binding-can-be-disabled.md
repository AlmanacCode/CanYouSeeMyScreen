# Wispr can show a Lens binding with Command Mode disabled

Read the `prefs.user.shortcuts` and `prefs.user.commandModeEnabled` fields in a copy of `~/Library/Application Support/Wispr Flow/config.json`. This install maps `59+63` to `lens` and has `commandModeEnabled=false`. In the installed `app.asar`, find the `Wispr Lens down` handler. It checks the mode flag before starting command capture, and the disabled branch can send a notification.

A matching entry in the bindings file alone does not prove that the other app will record. The separate Fn push-to-talk binding still matters when testing coexistence.
