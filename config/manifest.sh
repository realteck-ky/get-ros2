# Build manifest: the concatenation order of install.sh and setup-source.sh.
# Read by build.sh only (never at runtime).
#
# This is the single source of truth for fragment ordering. Both published
# scripts are assembled from this one table; a fragment carries the entry
# points (install, source, or both) that include it. Filtering the rows by a
# target reproduces that target's order exactly, so shared code stays in one
# place and cannot drift between the two scripts.
#
# row:  component <path under scripts/> [install] [source]
#   <path>          fragment file, relative to scripts/.
#   install         include in install.sh.
#   source          include in setup-source.sh.
#   A component with neither flag is a configuration error. A component with
#   both is byte-identical shared code (core/, pkgmgr/).
#
# Rules the build enforces:
#   - every component file exists;
#   - every scripts/**/*.sh file is listed exactly once (no orphans);
#   - the first component of each entry point is that entry point's header
#     (the only fragment permitted to carry a shebang).
#
# Layout convention (human-managed, column-aligned):
#   - group rows by layer with a blank line / comment between groups;
#   - shared components (install + source) sit at the position where both
#     entry points need them; entry-point-specific ones interleave freely.

# ---- entry-point header (the only shebang) --------------------------------
component core/header-install.sh                install
component core/header-source.sh                       source

# ---- shared output helpers ------------------------------------------------
component core/output.sh                        install source

# ---- argument parsing and platform detection ------------------------------
component bootstrap/usage-install.sh            install
component bootstrap/usage-source.sh                   source
component bootstrap/parse-args-install.sh       install
component bootstrap/parse-args-source.sh              source
component bootstrap/detect-platform-install.sh  install
component bootstrap/detect-platform-source.sh         source
component bootstrap/confirm-install.sh          install
component bootstrap/confirm-source.sh                 source

# ---- shared runtime scaffolding -------------------------------------------
component core/require-privileges.sh            install source
component core/cleanup.sh                       install source
component core/init-log-install.sh              install
component core/init-log-source.sh                     source
component core/matches.sh                       install source
component features/diagnose-install.sh          install
component features/diagnose-source.sh                 source
component core/run.sh                           install source
component core/run-root.sh                      install source

# ---- package-manager layer (dispatch + apt adapter + repository) ----------
component pkgmgr/apt/apt.sh                     install source
component pkgmgr/pkg-dispatch.sh                install source
component pkgmgr/apt/repository-install.sh      install
component pkgmgr/apt/repository-source.sh             source

# ---- source-build user selection and environment --------------------------
component bootstrap/select-user-source.sh             source
component core/run-user-source.sh                     source
component features/prepare-source-environment.sh      source
component features/next-steps-source.sh               source

# ---- feature entry and top-level main -------------------------------------
component features/install-ros.sh               install
component core/entrypoint-install.sh            install
component core/entrypoint-source.sh                   source
