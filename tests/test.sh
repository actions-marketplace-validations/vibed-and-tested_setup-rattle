#!/usr/bin/env bash
# Tests the scripts with a stand-in for the compiler, so it needs no download. CI tests the real one.
set -uo pipefail
repo=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
passed=0; bad=0
ok() { if eval "$2"; then passed=$((passed + 1)); echo "ok   $1"; else bad=$((bad + 1)); echo "FAIL $1"; cat "$tmp/log"; fi; }

# A fake release: "proving" a file fails if it contains the word WRONG.
mkdir -p "$tmp/pkg/rattle-x86_64-linux/bin" "$tmp/rel/v1"
pkg=$tmp/pkg/rattle-x86_64-linux
echo abc123 > "$pkg/UPSTREAM_COMMIT"
printf '#!/bin/sh\n' > "$pkg/bin/rattle"
cat > "$pkg/bin/rattle-run" <<'S'
#!/bin/sh
echo "args: $*"; echo "::error::injected"
for last; do :; done
! grep -rq WRONG "$last"
S
chmod +x "$pkg"/bin/*
tar -C "$tmp/pkg" -cf - rattle-x86_64-linux | zstd -q -o "$tmp/rel/v1/rattle-x86_64-linux.tar.zst"
sha=$(sha256sum "$tmp/rel/v1/rattle-x86_64-linux.tar.zst" | cut -d ' ' -f 1)
echo "flags: avx2" > "$tmp/cpu"; echo "flags: sse" > "$tmp/oldcpu"

fresh() {
  rm -rf "$tmp/runner"; mkdir "$tmp/runner"
  export RUNNER_TEMP=$tmp/runner GITHUB_PATH=$tmp/path GITHUB_ENV=$tmp/env GITHUB_OUTPUT=$tmp/output GITHUB_STEP_SUMMARY=$tmp/summary
  : > "$GITHUB_PATH"; : > "$GITHUB_ENV"; : > "$GITHUB_OUTPUT"; : > "$GITHUB_STEP_SUMMARY"
  export SETUP_BASE_URL=file://$tmp/rel SETUP_CPUINFO=$tmp/cpu SETUP_VERSION=v1 SETUP_SHA256=$sha
}
install() { bash "$repo/scripts/install.sh" > "$tmp/log" 2>&1; }
check() { (cd "$tmp/src" && CHECK_MODE=${2-proved} CHECK_PATHS=$1 RATTLE_HOME=$RUNNER_TEMP/rattle bash "$repo/scripts/check.sh") > "$tmp/log" 2>&1; }

fresh; SETUP_SHA256=$(printf '0%.0s' {1..64}); ok "wrong checksum is refused" '! install && grep -q "checksum mismatch" "$tmp/log" && [ ! -e "$RUNNER_TEMP/rattle" ]'
fresh; SETUP_VERSION=../x; ok "odd version is refused" '! install'
fresh; SETUP_VERSION=v2; ok "missing release is reported" '! install && grep -q "could not download" "$tmp/log"'
fresh; SETUP_CPUINFO=$tmp/oldcpu; ok "no AVX2 is reported" '! install && grep -q AVX2 "$tmp/log"'
fresh; ok "installs" 'install && grep -q "commit=abc123" "$GITHUB_OUTPUT" && grep -q "/rattle/bin" "$GITHUB_PATH"'
ok "second install reuses the first" 'SETUP_BASE_URL=file:///none install'

mkdir -p "$tmp/src/a/b" "$tmp/src/my crate/src"
echo fine > "$tmp/src/one.rt"; echo fine > "$tmp/src/a/b/two.rt"; echo WRONG > "$tmp/src/broken.rt"; echo fine > "$tmp/src/my crate/src/main.rt"
ok "good file passes" 'check one.rt && grep -q -- "--proved --build-only" "$tmp/log"'
ok "compiler output can't inject commands" 'awk "/stop-commands/{s=1} /::error::injected/{if(s)f=1} END{exit !f}" "$tmp/log"'
ok "broken proof fails" '! check broken.rt && grep -q "Rattle check failed" "$tmp/log"'
ok "one failure fails the lot, all are reported" '! check "*.rt" && grep -q "one.rt: proved" "$tmp/log" && grep -q "1 of 2 failed" "$tmp/log"'
ok "deep globs work" 'check "a/**/*.rt" && grep -q "two.rt: proved" "$tmp/log"'
ok "paths with spaces work" 'check "  my crate  " && grep -q "my crate: proved" "$tmp/log"'
ok "a typo is an error, not a pass" '! check "nope/*.rt" && grep -q "nothing matches" "$tmp/log"'
ok "a typo in a plain path is an error" '! check nope.rt && grep -q "nothing matches" "$tmp/log"'
ok "shell code in a path is not run" '! check "\$(touch $tmp/pwned)" && [ ! -e "$tmp/pwned" ]'
ok "unproved is never called proved" 'check one.rt unproved && grep -q "compiled, not proved" "$tmp/log"'
ok "unknown mode is refused" '! check one.rt maybe'
rm -rf "$RUNNER_TEMP/rattle"; ok "a missing compiler is reported as that" '! check one.rt && grep -q "not installed" "$tmp/log"'
echo "$passed passed, $bad failed"; [ "$bad" = 0 ]
