# Tests

Offline checks run with `texlua` (Lua 5.3) against stubbed game APIs; they are not in the release zip.

All of them at once (the release workflow does this too): `bash tests/run_all.sh`. One by one:

    cd tests
    for t in *_test.lua; do texlua "$t" ..; done      # each prints ok / FAIL lines
    for m in plain fakeguide noauct; do texlua smoke2.lua .. $m; done
    texlua orphans_test.lua .. fakeguide
    python3 globals_audit.py ..
    python3 lua51_check.py ..   # the game runs Lua 5.1: no //, bit operators or goto

