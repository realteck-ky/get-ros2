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
| `scripts/pkgmgr/<mgr>/` | one adapter per package manager (`apt` today) |
| `scripts/pkgmgr/pkg-dispatch.sh` | generated `pkg_*` dispatcher (the seam) |
| `scripts/features/` | install / diagnose / source-build features |
| `config/manifest.sh` | **concatenation order** of both scripts (one `component` row per fragment) |
| `config/platforms.sh` | OS rows, per-release rows (distro, codename, bootstrap sha256, status), supported architectures |
| `config/distros.sh` | distro availability, dev-tools packages, rosdep skip-keys |
| `config/bootstrap.sh` | ros2-<distro>-<apt,rpm> bootstrap package version |

## The manifest

`config/manifest.sh` is the single source of truth for fragment ordering.
Each row names one fragment and the entry points that include it:

```sh
# row:  component <path under scripts/> [install] [source]
component core/output.sh             install source   # shared code
component features/install-ros.sh    install          # install.sh only
```

`install.sh` is the `install` rows in file order; `setup-source.sh` is the
`source` rows in file order. Rows are grouped by layer with comments and
column-aligned for readability — `build.sh` collapses runs of whitespace
before parsing, so alignment never changes the generated output. The build fails when a component file is
missing, when a `scripts/**/*.sh` file is listed twice or not at all, or
when an entry point does not start with its header fragment.

A fragment appearing in both columns must be entry-point-neutral shared
code. Fragment hygiene (checked by the test suite): no shebang except the
per-entry-point header, no surrounding blank lines, trailing newline, and no
runtime reference to `scripts/`, `config/`, or `build.sh` — the published
scripts stay single-file self-contained.

## The package-manager seam

The feature layer (`install-ros.sh`, `prepare-source-environment.sh`) never
calls `apt-get` or an `apt_*` function directly. It calls the neutral
operations below, and `detect_platform` sets `PKG_MGR` from the `os_row`
table so the generated dispatcher routes each call to the selected adapter:

| Feature-layer call | Adapter function (apt) |
| --- | --- |
| `pkg_update <step>` | `apt_update` |
| `pkg_install <step> <pkg>...` | `apt_install` |
| `pkg_upgrade <step> <pkg>...` | `apt_upgrade` (installs `--only-upgrade`) |
| `pkg_enable_repository <step> <name>` | `apt_enable_repository` |
| `setup_repository` | `apt_setup_repository` (bootstrap the ROS 2 repo) |

Adapters implement the same signature: `$1` is the human-readable step name
passed to `run_root`, the rest are arguments. `build.sh` refuses to generate
when a `PKG_MGR` named by `os_row` has no adapter defining every operation,
so a new package manager cannot half-work.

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
| `#@skip_keys@` | `rosdep install --skip-keys` arguments | `skip_keys` |
| `#@bootstrap_version@` | bootstrap package version | `bootstrap_version` |
| `#@pkg_mgr_case@` | `case "$ID"` setting `PKG_MGR` per OS | `os_row` |
| `#@pkg_dispatch@` | one `pkg_<op>` dispatcher per operation | `os_row`, `PKG_OPS` |
| `#@pkg_repository_dispatch@` | `setup_repository` dispatcher | `os_row` |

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

1. `config/platforms.sh`: `os_row <id> <Display Name> <pkg mgr>`,
   `platform_row`s, and `arch_row <id> <arch>...`. `<pkg mgr>` must be a name
   listed in `PLATFORM_PKG_MGRS` in `build.sh` (add it there first).
2. `scripts/pkgmgr/<mgr>/<mgr>.sh`: a new adapter defining every operation in
   `PKG_OPS` (`update`, `install`, `upgrade`, `enable_repository`) plus
   `<mgr>_setup_repository` (bootstrap the ROS 2 repo). Model it on
   `scripts/pkgmgr/apt/` and add its rows to `config/manifest.sh`.
3. `scripts/bootstrap/detect-platform-*.sh`: add a `/etc/os-release` `$ID`
   branch for the OS. `PKG_MGR` is set automatically from `os_row` via the
   `#@pkg_mgr_case@` marker, so no per-OS dispatch code is written by hand.
4. Derived messages (unsupported-OS text, usage lists, the dispatcher) come
   from the config tables; only genuinely OS-specific text needs new fragments.
5. `sh build.sh && bash tests/build-scripts.sh`, then per-OS suites under
   `tests/` in a real container for that OS.

## Commit rules

- Commit generated scripts together with the fragment/config change.
- `sh build.sh --check` must pass before pushing (also enforced by
  `.github/workflows/check-generate.yml`).
