# Wispr can change the first letter at insertion

**Measured.** In a scratch text view, the first recording ended in a folder path. The next dictation continued immediately after its slash. The UUID's formatted text began with an uppercase letter. The helper inserted a lowercase initial and a trailing space. Exact comparison rejected the second paste and left the first recording on the clipboard.

**Reproduce.** During an authorized live window, run `Tests/Wispr/run.sh pair` with the signed development app installed. Leave the first line in the field and compare each inserted segment with that take's transcript. The first clipboard sample comes three seconds after the first release, during the next take.

**Avoid.** Use the session UUID to select the row. When checking the temporary clipboard, allow a change of initial case and one trailing ASCII space. Never accept an empty match. Preserve every other character, including punctuation and internal capitals.
