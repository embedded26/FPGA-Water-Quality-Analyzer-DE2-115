# Contributing

1. Create a branch, make the change, and add a test that fails without it.
2. Run the checks below.
3. Update the README, `docs/` and `CHANGELOG.md` if behaviour changes.
4. Open a pull request against `main`. It is merged when all checks pass.

## Checks

- `make lint` and `make -j4 test` must pass
- `make timing place-route test-project test-gates board` must pass, if `rtl/`, `sim/` or `quartus/` changed

The README describes how to install the tools.

## Rules

- Plain Verilog without vendor primitives, so that every module can be simulated with open tools.
- Every module has a testbench that checks itself and fails with an exit code. Change it together with the module.
- One clock. A signal from outside goes through two registers before it is used.
- A sensor fault must never show as SAFE.

## Releases

1. Name the "Unreleased" section of `CHANGELOG.md` after the version, with the date.
2. Write `docs/releases/vX.Y.Z.md`: what is new, how to upgrade, known limits.
3. Start the `Release` workflow on `main` without a version. That is a rehearsal and publishes nothing.
4. Start it again with the version. The workflow builds and checks everything and leaves a draft release.
5. Read the draft and publish it. That creates the tag `vX.Y.Z`.
