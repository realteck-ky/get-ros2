#!/usr/bin/env bash

setup_cli_test() {
    local source_script=$1 temp=$BATS_TEST_TMPDIR

    unset GET_ROS2_DISTRO GET_ROS2_VARIANT ROS_DISTRO ROS_HOME AMENT_PREFIX_PATH CMAKE_PREFIX_PATH SUDO_USER SUDO_UID
    mkdir -p "$temp/bin" "$temp/home"
    cp /etc/os-release "$temp/os-release"
    export HOME="$temp/home"
    export TEST_CALLS="$temp/calls"
    export TEST_FAIL_TOOL='' TEST_FAIL_MATCH='' TEST_FAIL_MESSAGE='Connection timed out'
    export TEST_KERNEL=Linux TEST_ARCH=amd64
    : > "$TEST_CALLS"

    cat > "$temp/bin/mock-command" <<'MOCK'
#!/bin/sh
name=${0##*/}
if [ -n "${TEST_CALLS:-}" ]; then
    printf '%s %s\n' "$name" "$*" >> "$TEST_CALLS"
fi

if [ "$name" = "$TEST_FAIL_TOOL" ] && [ -n "$TEST_FAIL_MATCH" ]; then
    case " $* " in
        *" $TEST_FAIL_MATCH "*)
            printf '%s\n' "$TEST_FAIL_MESSAGE" >&2
            exit 28 ;;
    esac
fi

case "$name" in
    id)
        case "$1" in
            -u) printf '0\n' ;;
            -un) printf 'root\n' ;;
            *) exit 1 ;;
        esac ;;
    dpkg)
        if [ "$1" = --print-architecture ]; then printf '%s\n' "$TEST_ARCH"; fi ;;
    dpkg-query) exit 1 ;;
    curl)
        while [ "$#" -gt 0 ] && [ "$1" != --output ]; do shift; done
        [ "$#" -ge 2 ] || exit 98
        printf 'mock repository package\n' > "$2" ;;
    sha256sum) : ;;
    rosdep)
        case "$1" in
            init) : > "$BATS_TEST_TMPDIR/rosdep-default.list" ;;
            update) : > "$HOME/rosdep-cache" ;;
            --version) printf 'rosdep mock\n' ;;
            *) exit 99 ;;
        esac ;;
    ros2)
        if [ "$1" = --help ]; then printf 'ROS 2 mock help\n'; fi ;;
    uname) printf '%s\n' "$TEST_KERNEL" ;;
    apt-get|locale-gen|add-apt-repository|cc|c++|cmake|git|vcs|colcon) : ;;
    *) exit 99 ;;
esac
MOCK
    chmod +x "$temp/bin/mock-command"
    for command in id dpkg dpkg-query curl sha256sum rosdep ros2 uname sudo runuser apt-get locale-gen \
        add-apt-repository cc c++ cmake git vcs colcon; do
        ln -s mock-command "$temp/bin/$command"
    done

    export PATH="$temp/bin:$PATH"

    TEST_OS_VERSION=$(sed -n 's/^VERSION_ID=//p' "$temp/os-release" | tr -d '"')
    export TEST_OS_VERSION
    TEST_SCRIPT="$temp/${source_script##*/}"
    export TEST_SCRIPT

    sed \
        -e "s|/etc/os-release|$temp/os-release|g" \
        -e "s|/etc/ros/rosdep/sources.list.d/20-default.list|$temp/rosdep-default.list|g" \
        -e "s|/etc/apt/sources.list.d/ros2.sources|$temp/ros2.sources|g" \
        -e "s|/tmp/get-ros2-source[.]|$temp/run.|g" \
        -e "s|/tmp/get-ros2[.]|$temp/run.|g" \
        -e "s|/opt/ros/|$temp/opt/ros/|g" \
        -e "s|PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin|PATH=$temp/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin|g" \
        "$source_script" > "$TEST_SCRIPT"
}
