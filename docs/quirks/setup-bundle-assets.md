# Removed assets can break a signed reinstall

The bundle script copies a fresh app over the installed app using ditto.
Files absent from the source can survive in the destination. Removing
the old setup skies produced a valid staged signature and an invalid
installed signature on the same run.

Check both bundles with `codesign --verify --deep --strict`. Compare the
resource filenames and move only the confirmed obsolete files aside,
then verify the installation again. For future installs, replacing the
whole bundle after staging would prevent stale resources.
