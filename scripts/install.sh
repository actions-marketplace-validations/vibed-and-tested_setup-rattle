#!/usr/bin/env bash
# Downloads a pinned Rattle toolchain, checks its SHA-256 and puts it on the PATH.
set -euo pipefail

fail() { echo "::error title=setup-rattle::$*"; exit 1; }

asset=rattle-x86_64-linux
# SETUP_BASE_URL and SETUP_CPUINFO exist for the tests.
base=${SETUP_BASE_URL:-https://github.com/mikamika06/rattleup/releases/download}
home=$RUNNER_TEMP/rattle

[[ $SETUP_VERSION =~ ^[A-Za-z0-9._-]+$ ]] || fail "'version' is not a valid release tag"
[[ $SETUP_SHA256 =~ ^[0-9a-f]{64}$ ]] || fail "'sha256' must be 64 lowercase hex characters"
[ "$(uname -sm)" = "Linux x86_64" ] || fail "Rattle only runs on x86-64 Linux. Use runs-on: ubuntu-24.04"
grep -qw avx2 "${SETUP_CPUINFO:-/proc/cpuinfo}" || fail "Rattle needs a processor with AVX2"
command -v zstd > /dev/null || fail "zstd is not installed on this runner"

if [ ! -x "$home/bin/rattle" ]; then
  work=$(mktemp -d "$RUNNER_TEMP/setup-rattle.XXXXXX")
  trap 'rm -rf "$work"' EXIT
  echo "Downloading Rattle ($SETUP_VERSION, about 1 GB)"
  curl -fsSL --retry 3 -o "$work/a.tar.zst" "$base/$SETUP_VERSION/$asset.tar.zst" ||
    fail "could not download release $SETUP_VERSION"
  actual=$(sha256sum "$work/a.tar.zst" | cut -d ' ' -f 1)
  [ "$actual" = "$SETUP_SHA256" ] || fail "checksum mismatch: expected $SETUP_SHA256, got $actual"
  mkdir "$work/out"
  zstd -dc "$work/a.tar.zst" | tar -xf - -C "$work/out"
  [ -x "$work/out/$asset/bin/rattle" ] || fail "the archive has no compiler in it"
  rm -rf "$home"
  mv "$work/out/$asset" "$home"
fi

commit=$(cat "$home/UPSTREAM_COMMIT")
echo "$home/bin" >> "$GITHUB_PATH"
echo "RATTLE_HOME=$home" >> "$GITHUB_ENV"
{ echo "rattle-home=$home"; echo "commit=$commit"; } >> "$GITHUB_OUTPUT"
echo "Installed Rattle, built from anthropics/rattle@$commit"
