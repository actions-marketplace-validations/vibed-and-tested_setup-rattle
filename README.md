# setup-rattle

**Check your [Rattle](https://github.com/anthropics/rattle) proofs on every push, without the 4 to 6 hour compiler build.**

```yaml
# .github/workflows/rattle.yml
name: Rattle
on: [push, pull_request]
permissions:
  contents: read
jobs:
  prove:
    runs-on: ubuntu-24.04
    steps:
      - uses: actions/checkout@v4
      - uses: vibed-and-tested/setup-rattle@v1
        with:
          check: |
            src/*.rt
            crates/my-crate
```

If a proof breaks, the run goes red and names the program. The run's page gets a table of what was proved and how long it took.

Unofficial. Not affiliated with or endorsed by Anthropic.

## Options

| Input | Default | What it does |
|---|---|---|
| `check` | none | Files or crate folders to check, one per line. Globs work. Leave it out to only install. |
| `mode` | `proved` | `proved` checks every proof. `unproved` only compiles, and guarantees nothing. |
| `version`, `sha256` | pinned | Use another toolchain release. Change both together. |

After this step, `rattle` and `rattle-run` are on the `PATH` for your own steps. The outputs are `rattle-home` and `commit`.

A pattern that matches nothing is an error, so a typo can't look like a pass. Programs are compiled and proved, never run.

## What you are trusting

- The compiler is a prebuilt binary from [mikamika06/rattleup](https://github.com/mikamika06/rattleup), which did the hard part. This action pins one release by SHA-256, so it can't change under you.
- The compiler inside has SHA-256 `f33002fbf311d44a0c1d4df229dbcbed5bdb06e401a992fb12f615fdc35747e0`. [jattle](https://github.com/crutcher/jattle/blob/de413f1fc391d8eb63b52d463f5d9fd834af164a/docs/TOOLCHAIN.md#building-rattle) built Rattle from source separately and reports the same hash. That is good evidence that the binary matches Anthropic's source, and you can build it yourself to check. This action's CI checks the hash on every run.
- That release includes recorded proofs of the standard library, which are reused and not checked again.
- Rattle is a research preview with known holes. A green tick is not a security audit.
- Pull requests can contain anything. Use `pull_request`, not `pull_request_target`, and give the job no secrets.

## Limits

x86-64 Linux with AVX2 only, so use an `ubuntu` runner. The download is about 1 GB and unpacks to about 3.7 GB. Crates use rattleup's layout: `src/main.rt`, with optional `specs/`, `lemmas/` and `proofs/`. If your project builds with Bazel, use [CS21B043/setup-rattle](https://github.com/CS21B043/setup-rattle) instead: it has the same name, but it sets up Rattle's Bazel rules too.

## Credits

Written with Claude. The toolchain is packaged by mikamika06, and Rattle is by Anthropic.

MIT licensed. The toolchain it downloads is Apache-2.0.
