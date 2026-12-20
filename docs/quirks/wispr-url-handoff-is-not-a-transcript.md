# A successful Wispr URL open does not confirm transcription

Run `zsh run-sink.zsh url '' '' speak` from `spikes/shortcut`. This posts the installed app's hands-free start and stop URLs and plays a synthetic phrase while the scratch field is focused. Both LaunchServices callbacks reported success. The field stayed empty even as the pasteboard change count increased twice. A repeated run created exactly one new formatted 2.4-second row in the copied history. The known phrase was absent from the new row.

Treat the callbacks as URL delivery receipts. The clipboard change count only records that some process changed the pasteboard. Neither is evidence of an owned dictation, a transcript, or a timestamp.
