#!/usr/bin/env bash
# Package-tool replacements for isolated regression tests only.
set -euo pipefail
root=$(cd -- "$(dirname -- "$0")/.." && pwd)
if [[ -f $root/bats-mode ]]; then
    MOCK_KERNEL=${TEST_KERNEL:-Linux} MOCK_ARCH=${TEST_ARCH:-amd64} MOCK_UID=${TEST_UID:-0}
    MOCK_SUDO_DENIED=${TEST_SUDO_DENIED:-0} MOCK_EXISTING_SOURCE=${TEST_DPKG_INSTALLED:-0}
    MOCK_BAD_CHECKSUM=${TEST_BAD_CHECKSUM:-0} MOCK_FAIL=${TEST_FAIL_TOOL:-} MOCK_CONTAINS=${TEST_FAIL_MATCH:-}
    MOCK_ERROR=${TEST_FAIL_MESSAGE:-Connection timed out} MOCK_STATUS=${TEST_FAIL_STATUS:-28}
    MOCK_APT_VERSION=${TEST_DPKG_VERSION:-} calls=${TEST_CALLS:-$root/calls}
elif [[ -n ${TEST_SOURCE_ROOT:-} ]]; then
    # shellcheck source=/dev/null
    source "$TEST_SOURCE_ROOT/config"
    MOCK_KERNEL=$KERNEL MOCK_ARCH=$ARCH MOCK_UID=$USER_ID MOCK_EXISTING_SOURCE=$EXISTING_APT
    MOCK_FAIL=$FAIL_TOOL MOCK_CONTAINS=$FAIL_MATCH MOCK_ERROR=$FAIL_TEXT MOCK_STATUS=28
    MOCK_APT_VERSION=$APT_VERSION calls=$TEST_SOURCE_ROOT/calls
    MOCK_SUDO_DENIED=0 MOCK_BAD_CHECKSUM=0
else
    # shellcheck source=/dev/null
    source "$root/config"
    MOCK_ERROR='Connection timed out' MOCK_STATUS=28 MOCK_APT_VERSION='' calls=$root/calls
fi
name=${0##*/}
{
    printf '%s' "$name"
    printf ' %s' "$@"
    printf '\n'
} >> "$calls"
if [[ "$name" == "$MOCK_FAIL" && "$*" == *"$MOCK_CONTAINS"* ]]; then
    if [[ "$name" == apt-get ]]; then
        [[ ${LC_ALL:-} == C && ${DEBIAN_FRONTEND:-} == noninteractive ]] || exit 97
    fi
    echo "$MOCK_ERROR" >&2
    exit "$MOCK_STATUS"
fi
case "$name" in
    uname) echo "$MOCK_KERNEL" ;;
    id)
        if [[ ${1:-} == -un ]]; then
            if [[ -n ${TEST_SOURCE_ROOT:-} ]]; then echo developer; else echo root; fi
        elif [[ $# == 2 && $1 == -u && $2 == developer ]]; then echo 1000
        else echo "$MOCK_UID"; fi ;;
    sudo)
        if [[ "$MOCK_SUDO_DENIED" == 1 ]]; then echo 'sudo: a password is required' >&2; exit 1; fi
        if [[ " $* " != *' -v '* ]]; then shift; exec "$@"; fi ;;
    dpkg) if [[ "$*" == --print-architecture ]]; then echo "$MOCK_ARCH"; fi ;;
    dpkg-query)
        [[ "$MOCK_EXISTING_SOURCE" == 1 ]] || exit 1
        if [[ $* == *"\${Version}"* ]]; then
            echo "$MOCK_APT_VERSION"
        else
            echo installed
        fi ;;
    curl)
        while [[ $# -gt 0 && $1 != --output ]]; do shift; done
        [[ $# -ge 2 ]] || exit 98
        if [[ "$MOCK_BAD_CHECKSUM" == 1 ]]; then
            echo corrupt > "$2"
        else
            printf 'test repository package\n' > "$2"
        fi ;;
    apt-get)
        [[ "$LC_ALL" == C && "$DEBIAN_FRONTEND" == noninteractive ]]
        [[ -z $(cat) ]] || { echo 'APT consumed installer input' >&2; exit 97; }
        if [[ " $* " == *' update '* ]]; then [[ "$*" == *APT::Update::Error-Mode=any* ]]; fi
        if [[ " $* " == *' install '* ]]; then [[ " $* " == *' --no-remove '* ]]; fi
        echo 'mock apt completed' ;;
    ros2)
        [[ "$*" == --help && -z "${ROS_DISTRO:-}" ]]
        if [[ -f $root/bats-mode ]]; then echo 'ROS 2 mock help'; else echo 'usage: ros2'; fi ;;
    getent) printf 'developer:x:1000:1000::%s:/bin/sh\n' "$HOME" ;;
    runuser)
        [[ $1 == -u && $2 == developer && $3 == -- ]] || exit 97
        shift 3
        exec "$@" ;;
    rosdep)
        case "$1" in
            init) : > "$root/rosdep-default.list" ;;
            update)
                if [[ -n ${TEST_SOURCE_ROOT:-} ]]; then
                    [[ $HOME == "$TEST_SOURCE_ROOT/home" && -z ${ROS_HOME:-} ]]
                    : > "$HOME/cache-updated"
                else
                    : > "$HOME/rosdep-cache"
                fi ;;
            --version) echo 'rosdep mock' ;;
            *) exit 99 ;;
        esac ;;
    locale-gen|add-apt-repository|cc|c++|cmake|git|vcs|colcon) ;;
    *) echo "Unexpected mock command: $name" >&2; exit 99 ;;
esac
