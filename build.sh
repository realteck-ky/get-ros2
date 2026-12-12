#!/bin/sh
# Build the published POSIX sh installers from fragments under scripts/.
#
# Usage:
#   sh build.sh            regenerate install.sh and setup-source.sh
#   sh build.sh --check    fail if the committed scripts differ from the
#                          generated output (writes nothing into the repo,
#                          so it is safe on read-only CI mounts)
#
# Determinism: running this twice produces byte-identical output. Fragments
# carry no shebang and no trailing blank line; exactly one blank line is
# inserted between consecutive fragments.
set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SCRIPTS=$ROOT/scripts
CONFIG=$ROOT/config

# Concatenation order is defined here and nowhere else. A fragment listed in
# both lists must be byte-identical shared code (core/), while *-install.sh
# and *-source.sh fragments are entry-point specific.
install_fragments='
core/header-install.sh
core/output.sh
bootstrap/usage-install.sh
bootstrap/parse-args-install.sh
bootstrap/detect-platform-install.sh
bootstrap/confirm-install.sh
core/require-privileges.sh
core/cleanup.sh
core/init-log-install.sh
core/matches.sh
features/diagnose-install.sh
core/run.sh
core/run-root.sh
pkgmgr/apt/apt.sh
pkgmgr/apt/repository-install.sh
features/install-ros.sh
core/entrypoint-install.sh
'

source_fragments='
core/header-source.sh
core/output.sh
bootstrap/usage-source.sh
bootstrap/parse-args-source.sh
bootstrap/detect-platform-source.sh
bootstrap/confirm-source.sh
core/require-privileges.sh
core/cleanup.sh
core/init-log-source.sh
core/matches.sh
features/diagnose-source.sh
core/run.sh
core/run-root.sh
pkgmgr/apt/apt.sh
pkgmgr/apt/repository-source.sh
bootstrap/select-user-source.sh
core/run-user-source.sh
features/prepare-source-environment.sh
features/next-steps-source.sh
core/entrypoint-source.sh
'

fail() {
    printf 'build.sh: %s\n' "$1" >&2
    exit 1
}

# Validate fragment lists before touching any output.
check_manifests() {
    # Normalise the newline-separated lists into space-separated words so the
    # membership tests below match reliably.
    ALL_FRAGMENTS=$(printf '%s\n' $install_fragments $source_fragments | tr '\n' ' ')
    for fragment in $ALL_FRAGMENTS; do
        [ -f "$SCRIPTS/$fragment" ] ||
            fail "fragment listed but missing: scripts/$fragment"
    done
    # Orphan check: every fragment file must be listed at least once.
    for fragment in $(cd "$SCRIPTS" && find . -type f -name '*.sh' | sed 's|^\./||' | sort); do
        case " $ALL_FRAGMENTS " in
            *" $fragment "*) ;;
            *) fail "fragment file not listed in any manifest: scripts/$fragment" ;;
        esac
    done
}

# Render one output script onto stdout.
render() {
    RENDER_LIST=$1
    RENDER_FIRST=1
    for fragment in $RENDER_LIST; do
        [ -f "$SCRIPTS/$fragment" ] ||
            fail "fragment listed but missing: scripts/$fragment"
        if [ "$RENDER_FIRST" -eq 1 ]; then
            RENDER_FIRST=0
        else
            printf '\n'
        fi
        render_fragment "$fragment"
    done
}

# Fragments are copied verbatim in this phase. config/-driven rendering hooks
# in here later without changing the concatenation contract.
render_fragment() {
    [ -f "$SCRIPTS/$1" ] || fail "fragment missing: scripts/$1"
    cat -- "$SCRIPTS/$1"
}

generate_to() {
    TARGET_DIR=$1
    check_manifests
    render "$install_fragments" > "$TARGET_DIR/install.sh" ||
        fail 'unable to render install.sh'
    render "$source_fragments" > "$TARGET_DIR/setup-source.sh" ||
        fail 'unable to render setup-source.sh'
    chmod 755 "$TARGET_DIR/install.sh" "$TARGET_DIR/setup-source.sh"
    # Every output must parse as POSIX sh before it is ever published.
    sh -n "$TARGET_DIR/install.sh" || fail 'generated install.sh does not parse'
    sh -n "$TARGET_DIR/setup-source.sh" || fail 'generated setup-source.sh does not parse'
}

usage() {
    printf 'usage: sh build.sh [--check | --print-manifest]\n'
}

case "${1:-}" in
    '')
        generate_to "$ROOT"
        printf 'build.sh: generated install.sh and setup-source.sh\n'
        ;;
    --print-manifest)
        # Emit "<target>\t<fragment>" lines in concatenation order.
        for fragment in $install_fragments; do
            printf 'install.sh\t%s\n' "$fragment"
        done
        for fragment in $source_fragments; do
            printf 'setup-source.sh\t%s\n' "$fragment"
        done
        ;;
    --check)
        [ "$#" -eq 1 ] || { usage; exit 2; }
        # Never write into the repository: CI mounts it read-only.
        CHECK_DIR=$(mktemp -d) || fail 'unable to create a temporary directory'
        # shellcheck disable=SC2064
        trap "rm -rf '$CHECK_DIR'" 0 INT TERM
        generate_to "$CHECK_DIR"
        CHECK_STATUS=0
        for script in install.sh setup-source.sh; do
            if [ ! -f "$ROOT/$script" ]; then
                printf 'build.sh: %s is missing from the repository\n' "$script" >&2
                CHECK_STATUS=1
                continue
            fi
            # cksum is POSIX; cmp is absent from RHEL base images.
            if [ "$(cksum < "$CHECK_DIR/$script")" != "$(cksum < "$ROOT/$script")" ]; then
                printf 'build.sh: %s is out of date; run: sh build.sh\n' "$script" >&2
                CHECK_STATUS=1
            fi
        done
        exit "$CHECK_STATUS"
        ;;
    -h|--help)
        usage
        ;;
    *)
        usage >&2
        exit 2
        ;;
esac
