#!/usr/bin/env bash
# bp.test.sh - tests for bin/bp. Run: bash test/bp.test.sh
#
# The tests drive bp from the command line. Stub `backpass` and `claude` programs on PATH record
# how bp calls them, so no test reads real sessions or spends tokens.
#
# The prose tests prove that the default mode is today's bp: they run the bp of commit f713420
# (the last change to bp before the lesson mode) and the current bp with the same stubs, and
# compare the output, the exit code and the calls.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/.." && pwd)
bp="$root/bin/bp"
fixtures="$here/fixtures/bp"
prose_base=f7134200b1f66599dea575186f849950a0d8dc4b

pass=0; fail=0
ok()  { pass=$((pass + 1)); echo "ok   $1"; }
bad() { fail=$((fail + 1)); echo "FAIL $1"; [ $# -lt 2 ] || printf '     %s\n' "$2"; }
check() { if eval "$2"; then ok "$1"; else bad "$1" "${3:-}"; fi; }

# setup: a new sandbox with a git repo, two accounts and the stubs. Sets $sb, $repo, $log.
setup() {
  sb=$(mktemp -d "${TMPDIR:-/tmp}/bp-test.XXXXXX")
  repo="$sb/projects/example-repo"
  log="$sb/calls.log"
  mkdir -p "$repo" "$sb/stubs" "$sb/account-a" "$sb/account-b"
  git -C "$repo" init -q
  printf '# Example repo\n- Keep it short.\n' > "$repo/AGENTS.md"
  git -C "$repo" add AGENTS.md
  git -C "$repo" -c user.name=t -c user.email=t@example.com commit -qm init

  # backpass stub: log the call; a full pass (no subcommand) writes the fixture proposal.
  # STUB_BACKPASS=none writes no proposal; STUB_BACKPASS=fail exits 3.
  cat > "$sb/stubs/backpass" <<EOF
#!/usr/bin/env bash
echo "backpass [\$*] config=\$(basename "\$CLAUDE_CONFIG_DIR") cwd=\$(basename "\$PWD")" >> "$log"
[ "\${STUB_BACKPASS:-}" = fail ] && { echo "backpass failed" >&2; exit 3; }
echo "backpass ran \$*"
case "\${1:-}" in
  ""|-*) [ "\${STUB_BACKPASS:-}" = none ] || { mkdir -p .backpass; cp "$fixtures/proposal.json" .backpass/proposal.json; } ;;
esac
exit 0
EOF

  # claude stub: log the arguments one per line, keep the prompt, print the fixture reply.
  # STUB_CLAUDE=rogue also edits AGENTS.md, as a model that ignores the read-only rule would.
  cat > "$sb/stubs/claude" <<EOF
#!/usr/bin/env bash
{ echo "claude config=\$(basename "\$CLAUDE_CONFIG_DIR") cwd=\$(basename "\$PWD")"; printf 'arg: %s\n' "\$@"; } >> "$log"
cat > "$sb/prompt.txt"
[ "\${STUB_CLAUDE:-}" = rogue ] && echo "- Rogue line." >> AGENTS.md
cat "$fixtures/correct-reply.md"
EOF
  chmod +x "$sb/stubs/backpass" "$sb/stubs/claude"
}

# runbp <bp script> [args...]: run bp in the sandbox, with BP_LESSON_MODE set to $BPMODE (unset
# when $BPMODE is empty). Sets $out, $err, $code.
runbp() {
  local script=$1; shift
  out=$(cd "$sb" && env -u BP_LESSON_MODE ${BPMODE:+BP_LESSON_MODE="$BPMODE"} PATH="$sb/stubs:$PATH" \
    BOSUN_ACCOUNTS="$sb/account-a $sb/account-b" BP_ROOTS="$sb/projects" BP_ACCOUNT_RULES="" \
    bash "$script" "$@" 2>"$sb/err.txt")
  code=$?
  err=$(cat "$sb/err.txt")
}

calls() { cat "$log" 2>/dev/null; }

# --- prose mode: the default, exactly as before ---------------------------------------------

old_bp=$(mktemp "${TMPDIR:-/tmp}/bp-old.XXXXXX")
if git -C "$root" show "$prose_base:bin/bp" > "$old_bp" 2>/dev/null; then
  for args in "example-repo" "example-repo apply" "example-repo status" "example-repo --since 90d"; do
    for mode in unset prose; do
      setup
      # shellcheck disable=SC2086
      BPMODE="" runbp "$old_bp" $args; o_out=$out; o_err=$err; o_code=$code; o_calls=$(calls)
      rm -f "$log"; rm -rf "$repo/.backpass"
      new_mode=""; [ "$mode" = unset ] || new_mode=prose
      # shellcheck disable=SC2086
      BPMODE=$new_mode runbp "$bp" $args
      check "prose mode ($mode) runs 'bp $args' exactly as the old bp" \
        '[ "$out" = "$o_out" ] && [ "$err" = "$o_err" ] && [ "$code" = "$o_code" ] && [ "$(calls)" = "$o_calls" ]' \
        "old: out=[$o_out] err=[$o_err] code=$o_code calls=[$o_calls] / new: out=[$out] err=[$err] code=$code calls=[$(calls)]"
      check "prose mode ($mode) never calls claude and writes no ladder file for 'bp $args'" \
        '! grep -q "^claude" "$log" && [ ! -e "$repo/.backpass/correct.md" ]'
      rm -rf "$sb"
    done
  done
else
  bad "prose mode comparison" "commit $prose_base is not in this clone; fetch the full history"
fi
rm -f "$old_bp"

# --- the setting ----------------------------------------------------------------------------

setup
BPMODE=ladder runbp "$bp" example-repo
check "an unknown BP_LESSON_MODE stops bp before backpass runs" \
  '[ "$code" = 2 ] && [ ! -s "$log" ] && grep -q "prose" <<<"$err" && grep -q "correct" <<<"$err"' "code=$code err=[$err] calls=[$(calls)]"
rm -rf "$sb"

# --- correct mode ---------------------------------------------------------------------------

runcorrect() { BPMODE=correct runbp "$bp" "$@"; }

# The past mistake: bp wrote lessons as prose into AGENTS.md through `backpass apply`.
setup
runcorrect example-repo apply
check "correct mode refuses 'bp apply', so bp never writes AGENTS.md" \
  '[ "$code" != 0 ] && ! grep -q "backpass \[apply" "$log" 2>/dev/null' "code=$code calls=[$(calls)]"
check "the refusal tells how to switch back to prose mode" 'grep -q "BP_LESSON_MODE=prose" <<<"$err"' "err=[$err]"
rm -rf "$sb"

setup
runcorrect example-repo --since 90d
check "correct mode first runs the full backpass pass with the same arguments, on the repo account" \
  '[ "$code" = 0 ] && [ "$(head -1 "$log")" = "backpass [--since 90d] config=account-a cwd=example-repo" ]' "code=$code err=[$err] calls=[$(calls)]"
check "correct mode then asks claude on the same account, in the repo" \
  'grep -qx "claude config=account-a cwd=example-repo" "$log"'
check "the ladder step runs on Opus in print mode" \
  'grep -qx "arg: -p" "$log" && grep -qx "arg: --model=opus" "$log"' "calls=[$(calls)]"
check "the ladder step can only read: dontAsk mode and no edit tools" \
  'grep -qx "arg: --permission-mode=dontAsk" "$log" && grep -q "^arg: --tools=" "$log" && ! grep "^arg: --tools=" "$log" | grep -qE "Edit|Write|NotebookEdit" && ! grep "^arg: --allowedTools=" "$log" | grep -qE "Edit|Write|git (commit|push|checkout|reset)"' "calls=[$(calls)]"
check "the ladder step is not saved as a session, so backpass never reads it as evidence" \
  'grep -qx "arg: --no-session-persistence" "$log"' "calls=[$(calls)]"
check "the ladder step tells claude that the prompt reply format wins over CLAUDE.md formats" \
  'grep -q "^arg: --append-system-prompt=.*reply format" "$log"' "calls=[$(calls)]"
check "the prompt holds the ladder, from architecture down to prose" \
  'grep -qi "architecture" "$sb/prompt.txt" && grep -qi "types\?" "$sb/prompt.txt" && grep -qi "lint" "$sb/prompt.txt" && grep -qi "test or hook" "$sb/prompt.txt" && grep -qi "prose" "$sb/prompt.txt"'
check "the prompt keeps the pstack MIT notice" \
  'grep -q "Lauren Tan" "$sb/prompt.txt" && grep -q "MIT" "$sb/prompt.txt"'
check "the prompt holds every lesson and the session that shows it" \
  'grep -q "Use the Money type for every price" "$sb/prompt.txt" && grep -q "Run the schema check before a migration" "$sb/prompt.txt" && grep -q "00000000-0000-4000-8000-000000000003" "$sb/prompt.txt"'
check "the prompt asks for a proof that the new check fails on the past mistake" \
  'grep -qi "fails on the past mistake" "$sb/prompt.txt"'
check "the prompt asks for proposed ship task text and forbids writing AGENTS.md" \
  'grep -q "ship:" "$sb/prompt.txt" && grep -qi "do not .*AGENTS.md" "$sb/prompt.txt"'
check "the ship tasks go to .backpass/correct.md, which git ignores" \
  'cmp -s "$repo/.backpass/correct.md" "$fixtures/correct-reply.md" && [ -z "$(git -C "$repo" status --porcelain)" ]'
check "bp shows the rung it picked for each lesson" \
  'grep -q "1\. \[type\] Use the Money type for every price" <<<"$err" && grep -q "2\. \[test or hook\] Run the schema check before a migration" <<<"$err"' "err=[$err]"
check "a first run, with no earlier proposal, prints no shell error" \
  '! grep -qi "no such file" <<<"$err"' "err=[$err]"
check "bp keeps the backpass output on stdout" 'grep -q "backpass ran --since 90d" <<<"$out"' "out=[$out]"
rm -rf "$sb"

setup
runcorrect example-repo status
check "correct mode passes 'bp status' to backpass and skips the ladder step" \
  '[ "$code" = 0 ] && grep -q "backpass \[status\]" "$log" && ! grep -q "^claude" "$log"' "code=$code calls=[$(calls)]"
rm -rf "$sb"

setup
STUB_BACKPASS=none runcorrect example-repo
check "correct mode skips the ladder step when backpass writes no new proposal" \
  '[ "$code" = 0 ] && ! grep -q "^claude" "$log" && grep -qi "no new lessons" <<<"$err"' "code=$code err=[$err] calls=[$(calls)]"
rm -rf "$sb"

setup
STUB_BACKPASS=fail runcorrect example-repo
check "correct mode stops with the backpass exit code when backpass fails" \
  '[ "$code" = 3 ] && ! grep -q "^claude" "$log"' "code=$code calls=[$(calls)]"
rm -rf "$sb"

setup
STUB_CLAUDE=rogue runcorrect example-repo
check "correct mode fails loudly when the ladder step changes the repo" \
  '[ "$code" != 0 ] && grep -qi "changed the repo" <<<"$err"' "code=$code err=[$err]"
rm -rf "$sb"

echo
echo "$pass passed, $fail failed"
[ "$fail" = 0 ]
