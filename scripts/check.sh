#!/usr/bin/env bash
# Checks each file or crate in CHECK_PATHS, and reports the results on the run's page.
# It compiles and proves programs but never runs them.
set -euo pipefail
shopt -s nullglob globstar

fail() { echo "::error title=setup-rattle::$*"; exit 1; }

case $CHECK_MODE in
  proved) good="proved" ;;
  unproved) good="compiled, not proved" ;;
  *) fail "'mode' must be proved or unproved" ;;
esac

run=$RATTLE_HOME/bin/rattle-run
[ -x "$run" ] || fail "Rattle is not installed at $RATTLE_HOME"

targets=()
while IFS= read -r pattern; do
  pattern=${pattern%$'\r'}
  pattern="${pattern#"${pattern%%[![:space:]]*}"}"
  pattern="${pattern%"${pattern##*[![:space:]]}"}"
  [ -n "$pattern" ] || continue
  found=()
  # With IFS empty, a glob expands but spaces in a path don't split it.
  # shellcheck disable=SC2086
  while IFS= read -r match; do
    [ ! -e "$match" ] || found+=("$match")
  done < <(IFS=; printf '%s\n' $pattern)
  # A typo must not look like a pass.
  [ ${#found[@]} -gt 0 ] || fail "nothing matches '$pattern'"
  targets+=("${found[@]}")
done <<< "$CHECK_PATHS"
[ ${#targets[@]} -gt 0 ] || fail "'check' lists no files"

log=$(mktemp)
trap 'rm -f "$log"' EXIT
failed=0
{ echo "### Rattle"; echo; echo "| Program | Result | Time |"; echo "|---|---|---|"; } >> "$GITHUB_STEP_SUMMARY"

for target in "${targets[@]}"; do
  start=$SECONDS
  status=0
  "$run" "--$CHECK_MODE" --build-only "$(realpath "$target")" > "$log" 2>&1 || status=$?
  # The compiler quotes source code, which must not be read as workflow commands.
  token=stop-$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
  echo "::group::$target"
  echo "::stop-commands::$token"
  cat "$log"
  echo
  echo "::$token::"
  echo "::endgroup::"
  if [ "$status" = 0 ]; then
    result=$good
  else
    result="**FAILED**"
    failed=$((failed + 1))
    echo "::error title=Rattle check failed::$target (see the log)"
  fi
  echo "$target: $result"
  echo "| \`$target\` | $result | $((SECONDS - start))s |" >> "$GITHUB_STEP_SUMMARY"
done

[ "$failed" = 0 ] || fail "$failed of ${#targets[@]} failed"
