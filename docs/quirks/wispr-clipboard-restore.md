# A blocked paste still restores the old clipboard

**Measured on 1.6.1898.** With a scratch editor focused, the companion emitted
Command-V. Dropping both edges kept the field empty. In two trials an 800 ms
wait after formatting let our write land at 1.317 and 1.214 seconds after stop.
Flow replaced it at 1.520 and 1.410 seconds. A separate earlier probe saw
restoration only 511 ms after Flow's first write.

**Measured workaround.** Run `zsh Tests/Wispr/run.sh 22` from the root.
Observe the change count before stop and wait for two changes, up to 1.8 s
after formatting. All 20 spoken pastes survived the next second. The count
only gates publication. It never supplies text or identifies the take.

**Unverified.** Other clipboard writers can also advance this global counter.
A later delivery, another paste mechanism or a restarted helper could escape
the guard. Check again before accepting another Flow version.

**Measured fast path, supersedes the wait.** Give the test editor a Paste
menu command. Otherwise it can stay empty even when no filter is installed.
With the menu, 10/10 unfiltered controls pasted. On blocked takes Flow
sometimes wrote its bare result again about a second later. Publishing on
the companion's attempted paste and repairing only the expected prior or
temporary value worked on 20/20 Fn-first holds at three seconds. The
longest observed interruption was 5.7 ms. A writer may clear the board
before setting its item, so retry an empty read once. Reproduce with
`zsh Tests/Wispr/run.sh branch fnUp 10 170` and repeat for `ctrlUp`.

**Measured cancellation.** Calling stop and discarding the result still
changed the clipboard ten times out of ten. Dismissing the owned UUID with
the configured Escape binding and retaining a snapshot for any raced
result preserved it ten times out of ten. Reproduce with
`zsh Tests/Wispr/run.sh branch cancel 10 170`.
