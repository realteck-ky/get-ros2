# `scripts/` and `config/` — how the published installers are built

`install.sh` and `setup-source.sh` are **generated files**. Never edit them
directly; change a fragment under `scripts/` or a row under `config/`, then
regenerate:

```sh
sh build.sh            # rewrite install.sh and setup-source.sh
sh build.sh --check    # fail (write nothing) if the committed scripts drifted
sh build.sh --print-manifest   # list "<target>\t<fragment>" in concatenation order
```

`build.sh` is POSIX sh, dependency-free, and deterministic: two runs produce
byte-identical output, and `--check` never writes into the repository (CI
mounts it read-only). `tests/build-scripts.sh` enforces all of this, plus
config-table validation, on every push.

## Layout

| Path | Role |
| --- | --- |
| `scripts/core/` | shared code: output helpers, `run`/`run_root`, cleanup, entrypoints |
| `scripts/bootstrap/` | usage, argument parsing, platform detection, confirmation |
| `scripts/pkgmgr/<mgr>/` | one directory per package manager (`apt` today) |
| `scripts/features/` | install / diagnose / source-build features |
| `config/platforms.sh` | OS rows, per-release rows (distro, codename, bootstrap sha256, status), supported architectures |
| `config/distros.sh` | distro availability, dev-tools packages, rosdep skip-keys |
| `config/bootstrap.sh` | ros2-<distro>-<apt,rpm> bootstrap package version |

Concatenation order lives only in `build.sh` (`install_fragments` /
`source_fragments`). A fragment appearing in both lists must be
entry-point-neutral shared code. Fragment hygiene (checked by the test
suite): no shebang except the per-entry-point header, no surrounding blank
lines, trailing newline, and no runtime reference to `scripts/`, `config/`,
or `build.sh` — the published scripts stay single-file self-contained.

## Markers

A fragment line that is exactly `#@directive [args]@` is replaced by
generated shell. `#@token@` inside a line is replaced inline. Any `#@`
surviving into the output fails the build.

| Marker | Expands to | Driven by |
| --- | --- | --- |
| `#@platform_case <os>@` | `case "$VERSION_ID"` with supported versions and EOL messages | `platform_row` |
| `#@arch_case <os>@` | supported architectures + `E_ARCH` message | `arch_row` |
| `#@wsl_versions@` | "Ubuntu 22.04, 24.04, or 26.04" | supported rows |
| `#@distro_whitelist install@` / `... source@` | `--distro` acceptance case | `distro_row` |
| `#@distro_tools@` | per-distro dev-tools package case | `distro_tools` |
| `#@skip_keys@ | `rosdep install --skip-keys` arguments | `skip_keys` |
| `#@bootstrap_version@` | bootstrap package version | `bootstrap_version` |

## Adding a supported release (same OS, e.g. Ubuntu 28.04)

1. `config/platforms.sh`: add a `platform_row`
   (`<os> <version> <distro> <codename> <sha256-of-bootstrap-package> supported [rolling]`).
   The sha256 must be the real published checksum — verify it before
   committing (see `tests/verify-download.sh` conventions in AGENTS-style docs).
2. `config/distros.sh`: ensure the distro has a `distro_row` (plus
   `distro_tools` / `skip_keys` if it is offered by `setup-source.sh`).
3. `sh build.sh`, review the diff (detection tables and derived messages
   change), run `bash tests/build-scripts.sh` and the other suites.
4. Update `README.md` tables — but never touch the
   `<!-- BEGIN verify-* -->` marked blocks; `tests/verify-download.sh` parses them.

## Adding a new OS (mechanism, not yet exercised)

The layer structure is ready, but only Ubuntu/apt is implemented so far:

1. `config/platforms.sh`: `os_row <id> <Display Name>`, `platform_row`s, and
   `arch_row <id> <arch>...`.
2. `scripts/pkgmgr/<mgr>/`: a new directory with `<mgr>.sh`
   (`<mgr>_install` / `<mgr>_refresh` wrappers) plus any
   `repository-*.sh`, modelled on `scripts/pkgmgr/apt/`.
3. `scripts/bootstrap/detect-<os>-*.sh`: OS discrimination
   (`/etc/os-release` `$ID` branch) and register the fragments in the
   `install_fragments` / `source_fragments` lists in `build.sh` at the same
   relative positions as the Ubuntu ones.
4. Derived messages (unsupported-OS text, usage lists) come from the config
   tables; only genuinely OS-specific text needs new fragments.
5. `sh build.sh && bash tests/build-scripts.sh`, then per-OS suites under
   `tests/` in a real container for that OS.

## Commit rules

- Commit generated scripts together with the fragment/config change.
- `sh build.sh --check` must pass before pushing (also enforced by
  `.github/workflows/check-generate.yml`).
