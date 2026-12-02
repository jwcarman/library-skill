#!/usr/bin/env bash
# check-structure.mjs passes this skill, and refuses each broken shape with a line naming the fix.
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
script="$here/../skills/library-skill/scripts/check-structure.mjs"
failed=0
expect() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; failed=1; fi; }
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

out="$(node "$script" "$here/../skills/library-skill" 2>&1)"; code=$?
expect "library-skill: exit 0" '[ "$code" -eq 0 ]'
expect "library-skill: ok" 'grep -q "^ok: " <<<"$out"'

# A skill with one long reference whose Contents matches its headings.
make_skill() {
  rm -rf "$work/s" && mkdir -p "$work/s/references"
  printf -- '---\nname: demo\ndescription: Builds demos. Use it when asked for a demo.\n---\n\n# demo\n\n| Task | Read |\n| --- | --- |\n| A demo | `references/long.md` (~%s tokens) |\n' "$1" >"$work/s/SKILL.md"
  {
    printf '# Long\n\n## Contents\n\n- Rules — what to do\n- Steps\n\n## Rules\n\n'
    for i in $(seq 1 100); do echo "line $i"; done
    printf '```\n## Not a heading\n```\n\n## Steps\n\nlast\n'
  } >"$work/s/references/long.md"
}
size() { echo $(( $(wc -c <"$work/s/references/long.md") / 4 )); }

make_skill 1; make_skill "$(size)"
out="$(node "$script" "$work/s" 2>&1)"; code=$?
expect "matching Contents: exit 0" '[ "$code" -eq 0 ]'

make_skill 1; make_skill "$(size)"; sed -i.bak '/^- Steps$/d' "$work/s/references/long.md"
out="$(node "$script" "$work/s" 2>&1)"; code=$?
expect "a heading missing from Contents: exit 1" '[ "$code" -eq 1 ]'
expect "names the mismatch" 'grep -q "long.md: Contents lists \[Rules\], the ## headings are \[Rules | Steps\]" <<<"$out"'

make_skill 1; make_skill "$(size)"; sed -i.bak '/^## Contents$/d' "$work/s/references/long.md"
out="$(node "$script" "$work/s" 2>&1)"; code=$?
expect "no Contents: names the fix" 'grep -q "long.md: .* lines and no \"## Contents\"" <<<"$out"'

make_skill 9999
out="$(node "$script" "$work/s" 2>&1)"
expect "a wrong size label: names both sizes" 'grep -q "says ~9999 tokens, the file is ~" <<<"$out"'

make_skill 1; make_skill "$(size)"; echo "x" >"$work/s/references/orphan.md"
out="$(node "$script" "$work/s" 2>&1)"
expect "an unlinked reference: named" 'grep -q "references/orphan.md is not linked" <<<"$out"'

make_skill 1; make_skill "$(size)"; sed -i.bak 's/^description: Builds/description: You build/' "$work/s/SKILL.md"
out="$(node "$script" "$work/s" 2>&1)"
expect "a second-person description: named" 'grep -q "description starts in the first or second person" <<<"$out"'

make_skill 1; make_skill "$(size)"; for i in $(seq 1 500); do echo "x" >>"$work/s/SKILL.md"; done
out="$(node "$script" "$work/s" 2>&1)"
expect "a SKILL.md body over 500 lines: named" 'grep -q "keep it under 500" <<<"$out"'

exit "$failed"
