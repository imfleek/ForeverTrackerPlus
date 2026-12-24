#!/usr/bin/env bash
# Every check at once (also run by .github/workflows/release.yml before a release). Exit code 1 when one fails.
# Most test files end with exit code 0 even when a check failed, so their output is searched for FAIL too.
# Usage: bash tests/run_all.sh     (needs Lua 5.4 as texlua, lua5.4 or lua, and Python 3)
cd "$(dirname "$0")" || exit 1
for l in texlua lua5.4 lua; do command -v "$l" >/dev/null 2>&1 && { LUA="$l"; break; }; done
[ -n "$LUA" ] || { echo "no Lua found"; exit 1; }
PY=python3; python3 -c '' >/dev/null 2>&1 || PY=python
export LUA LUA_INIT_5_4='unpack=unpack or table.unpack; loadstring=loadstring or load'
O=$(mktemp -d); export O
# one <name> <text that must be in the output, or -> <command...>
one() {
	local name="$1" want="$2" out rc; shift 2
	out=$("$@" 2>&1); rc=$?
	if [ $rc != 0 ] || echo "$out" | grep -qE "FAIL|LOAD ERROR|traceback" || { [ "$want" != - ] && ! echo "$out" | grep -qF "$want"; }; then
		{ echo "== $name (exit code $rc)"; echo "$out" | grep -E "FAIL|rror|traceback" | cut -c1-300 | head -12; echo "$out" | tail -2 | cut -c1-300; } > "$O/$name.bad"
	fi
	echo x > "$O/$name.ran"
}
export -f one
for m in plain fakeguide noauct; do one "smoke2_$m" "slash" "$LUA" smoke2.lua .. "$m" & done
one orphans_test.lua "ALL OK" "$LUA" orphans_test.lua .. fakeguide &
one globals_audit.py clean "$PY" globals_audit.py .. &
one lua51_check.py clean "$PY" lua51_check.py .. &
for t in *_test.lua; do [ "$t" = orphans_test.lua ] || echo "$t"; done | xargs -P "${JOBS:-6}" -I{} bash -c 'one "{}" - "$LUA" "{}" ..'
wait
cat "$O"/*.bad 2>/dev/null
# on GitHub: each failed check as an annotation, readable on the run's page
[ -n "$GITHUB_ACTIONS" ] && for b in "$O"/*.bad; do [ -f "$b" ] && echo "::error::$(head -c 900 "$b" | tr '\n' '|')"; done
bad=$(ls "$O"/*.bad 2>/dev/null | wc -l); ran=$(ls "$O"/*.ran | wc -l)
rm -rf "$O"
echo "$ran checks run, $bad failed"
[ "$bad" = 0 ] && [ "$ran" -gt 100 ]
