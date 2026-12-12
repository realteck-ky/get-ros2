#!/usr/bin/env bash
# Contract tests for build.sh and the scripts/ fragment layout.
# Hermetic: never writes into the repository; works on read-only checkouts.
set -euo pipefail
directory=$(cd -- "$(dirname -- "$0")" && pwd)
root=$(cd -- "$directory/.." && pwd)
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
count=0
ok() {
    count=$((count + 1))
    printf 'ok %s - %s\n' "$count" "$1"
}
fail() {
    printf 'FAIL %s\n' "$1" >&2
    exit 1
}

copy_repo() {
    local target=$1
    mkdir -p "$target"
    cp -R "$root/build.sh" "$root/scripts" "$target/"
    [ ! -d "$root/config" ] || cp -R "$root/config" "$target/"
}

# 1. The committed scripts match the fragments.
sh "$root/build.sh" --check || fail 'build.sh --check reports drift; run: sh build.sh'
ok 'generated output matches the committed scripts'

# 2. --check never writes into the repository.
before=$(find "$root" -path "$root/.git" -prune -o -type f -print | sort |
    xargs cksum 2>/dev/null | cksum)
sh "$root/build.sh" --check >/dev/null
after=$(find "$root" -path "$root/.git" -prune -o -type f -print | sort |
    xargs cksum 2>/dev/null | cksum)
[ "$before" = "$after" ] || fail '--check modified files inside the repository'
ok '--check leaves the repository untouched'

# 3. Generation is deterministic and independent of the current directory.
copy_repo "$sandbox/run1"
copy_repo "$sandbox/run2"
(cd / && sh "$sandbox/run1/build.sh" > /dev/null)
(cd "$sandbox/run2" && sh ./build.sh > /dev/null)
cmp -s "$sandbox/run1/install.sh" "$root/install.sh" ||
    fail 'generated install.sh differs from the committed file'
cmp -s "$sandbox/run1/setup-source.sh" "$root/setup-source.sh" ||
    fail 'generated setup-source.sh differs from the committed file'
cmp -s "$sandbox/run1/install.sh" "$sandbox/run2/install.sh" ||
    fail 'two runs produced different install.sh'
cmp -s "$sandbox/run1/setup-source.sh" "$sandbox/run2/setup-source.sh" ||
    fail 'two runs produced different setup-source.sh'
ok 'generation is deterministic and location-independent'

# 4. Generated permissions are 755 (deterministic, not umask-dependent).
perms="$(stat -c %a "$sandbox/run1/install.sh") $(stat -c %a "$sandbox/run1/setup-source.sh")"
[ "$perms" = "755 755" ] || fail "generated permissions are $perms, expected 755 755"
ok 'generated scripts are mode 755'

# 5. Drift detection fires when a fragment changes.
printf '\n# drift\n' >> "$sandbox/run1/scripts/core/matches.sh"
sh "$sandbox/run1/build.sh" --check >/dev/null 2>&1 &&
    fail '--check accepted a drifted fragment'
ok '--check fails when a fragment drifts from the committed scripts'

# 6. A missing listed fragment is reported.
copy_repo "$sandbox/run3"
rm "$sandbox/run3/scripts/core/run.sh"
sh "$sandbox/run3/build.sh" --check 2>"$sandbox/run3.err" &&
    fail '--check accepted a missing fragment'
grep -q 'fragment listed but missing' "$sandbox/run3.err" ||
    fail '--check did not name the missing fragment'
ok 'missing fragments are reported by name'

# 7. An unlisted fragment file is reported (orphan check).
copy_repo "$sandbox/run4"
printf '\n# orphan\n' > "$sandbox/run4/scripts/core/orphan.sh"
sh "$sandbox/run4/build.sh" --check 2>"$sandbox/run4.err" &&
    fail '--check accepted an orphan fragment'
grep -q 'not listed in any manifest' "$sandbox/run4.err" ||
    fail '--check did not name the orphan fragment'
ok 'orphan fragment files are reported'

# 8. Fragment hygiene: only the header of each entry point may carry a
# shebang (it becomes line 1 of the published script); no fragment may be
# bounded by blank lines; every fragment ends with a newline.
first_fragments=$(sh "$root/build.sh" --print-manifest |
    awk -F '\t' '!seen[$1]++ { print $2 }')
for fragment in $(cd "$root/scripts" && find . -type f -name '*.sh' | sed 's|^\./||' | sort); do
    case $'\n'"$first_fragments"$'\n' in
        *$'\n'"$fragment"$'\n'*)
            [ "$(head -n 1 "$root/scripts/$fragment")" = '#!/bin/sh' ] ||
                fail "header fragment lacks the shebang on line 1: $fragment"
            tail -n +2 "$root/scripts/$fragment" | grep -q '^#!' &&
                fail "header fragment repeats a shebang: $fragment"
            ;;
        *)
            head -n 1 "$root/scripts/$fragment" | grep -q '^#!' &&
                fail "fragment starts with a shebang: $fragment"
            ;;
    esac
    [ -n "$(head -n 1 "$root/scripts/$fragment")" ] ||
        fail "fragment starts with a blank line: $fragment"
    [ -n "$(tail -n 1 "$root/scripts/$fragment")" ] ||
        fail "fragment ends with a blank line: $fragment"
    [ -z "$(tail -c 1 "$root/scripts/$fragment")" ] ||
        fail "fragment has no trailing newline: $fragment"
done
ok 'fragments carry no shebangs and no surrounding blank lines'

# 9. Both entry points parse and expose --help without touching the system.
sh -n "$root/install.sh" || fail 'install.sh does not parse'
sh -n "$root/setup-source.sh" || fail 'setup-source.sh does not parse'
ok 'generated scripts parse as POSIX sh'

for script in install.sh setup-source.sh; do
    "$root/$script" --help > "$sandbox/help.out" 2> "$sandbox/help.err" ||
        fail "$script --help exited non-zero"
    grep -q 'UNOFFICIAL' "$sandbox/help.out" ||
        fail "$script --help lost the UNOFFICIAL notice"
    "$root/$script" --bogus >/dev/null 2>&1 &&
        fail "$script accepted an unknown argument"
done
ok '--help and unknown-argument handling work on both entry points'

# 10. Self-containment: the published scripts must not reference the
# repository at runtime (curl | sh contract). Strip comments first so the
# generation banner cannot satisfy the greps.
for script in install.sh setup-source.sh; do
    sed '/^[[:space:]]*#/d' "$root/$script" > "$sandbox/stripped"
    grep -Eq 'scripts/|config/|build\.sh' "$sandbox/stripped" &&
        fail "$script references the repository at runtime"
    # Allowed dot-sources: the system os-release, the installed ROS setup file
    # ($1 = /opt/ros/<distro>/setup.sh), and guidance text printed for users.
    while IFS= read -r line; do
        case "$line" in
            *'. /etc/os-release'* | *'. "$1"'* | *'. /opt/ros/'* | *'. "\$HOME/ros2_'*) ;;
            *) fail "$script dot-sources an unexpected target: $line" ;;
        esac
    done < <(grep -E '(^|[;&|(]|[[:space:]])\.[[:space:]]+"?\$?[^=)]' "$sandbox/stripped" || true)
    grep -Eq 'eval[[:space:]]+"\$\(' "$sandbox/stripped" &&
        fail "$script contains eval \"\$(...)\""
done
ok 'published scripts are self-contained (no repo paths, no eval substitution)'

printf 'Passed %s build script checks\n' "$count"
