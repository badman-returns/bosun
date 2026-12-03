#!/usr/bin/env bash
# lavish-session-hook.test.sh - tests for bin/lavish-axi-session-hook.
# Run: bash test/lavish-session-hook.test.sh
#
# A stub `lavish-axi` on PATH prints a fixed home view, so no test needs Lavish.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
hook="$(cd "$here/.." && pwd)/bin/lavish-axi-session-hook"

pass=0; fail=0
ok()  { pass=$((pass + 1)); echo "ok   $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; [ $# -lt 2 ] || printf '     %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }

sb=$(mktemp -d "${TMPDIR:-/tmp}/lavish-hook-test.XXXXXX")
trap 'rm -rf "$sb"' EXIT
mkdir -p "$sb/stubs"

# stub: STUB_LAVISH=fail exits 1; otherwise it prints the home view with $STUB_ROWS sessions.
cat > "$sb/stubs/lavish-axi" <<'STUB'
#!/usr/bin/env bash
[ "${STUB_LAVISH:-}" = fail ] && exit 1
echo 'bin: ~/bin/lavish-axi'
echo 'description: "Lavish Editor helps agents."'
echo "sessions[3]{file,status,url,pending_prompts,listener}:"
echo '  /work/a.html,open,"http://127.0.0.1:1/session/a",0,none'
echo '  /work/b, with comma.html,feedback,"http://127.0.0.1:1/session/b",2,none'
echo '  /work/c.html,open,"http://127.0.0.1:1/session/c",0,none'
echo 'visual_guidance[2]: "Use hierarchy","Show, do not tell"'
echo 'playbooks[2]{id,use_when}:'
echo '  diagram,"Explain flows"'
echo '  table,"Dense records"'
echo 'help[1]: "Run `lavish-axi <html-file>` to open a session."'
STUB
chmod +x "$sb/stubs/lavish-axi"

out=$(PATH="$sb/stubs:$PATH" "$hook"); rc=$?
check "exits 0" '[ $rc -eq 0 ]'
check "keeps only the session with pending prompts" \
  'printf "%s\n" "$out" | grep -q "/work/b, with comma.html" && ! printf "%s\n" "$out" | grep -qE "/work/(a|c)\.html"' "$out"
check "rewrites the session count to the kept rows" \
  'printf "%s\n" "$out" | grep -qx "sessions\[1\]{file,status,url,pending_prompts,listener}:"' "$out"
check "says how many sessions it hid and how to see them" \
  'printf "%s\n" "$out" | grep -q "(1 of 3). Run \`lavish-axi\` for all."' "$out"
check "drops visual_guidance and the playbooks block" \
  '! printf "%s\n" "$out" | grep -qE "^visual_guidance|^playbooks|^  diagram|^  table"' "$out"
check "keeps the description and the help" \
  'printf "%s\n" "$out" | grep -q "^description:" && printf "%s\n" "$out" | grep -q "^help\[1\]"' "$out"

out=$(PATH="$sb/stubs:$PATH" STUB_LAVISH=fail "$hook"); rc=$?
check "a failing lavish-axi prints nothing and exits 0" '[ $rc -eq 0 ] && [ -z "$out" ]' "rc=$rc out=$out"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
