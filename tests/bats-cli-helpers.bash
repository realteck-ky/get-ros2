#!/usr/bin/env bash

setup_cli_test() {
    local source_script=$1 temp=$BATS_TEST_TMPDIR sha

    unset GET_ROS2_DISTRO GET_ROS2_VARIANT ROS_DISTRO ROS_HOME AMENT_PREFIX_PATH CMAKE_PREFIX_PATH SUDO_USER SUDO_UID
    mkdir -p "$temp/bin" "$temp/home"
    cp /etc/os-release "$temp/os-release"
    export HOME="$temp/home"
    export TEST_CALLS="$temp/calls"
    export TEST_BAD_CHECKSUM=0 TEST_SUDO_DENIED=0 TEST_DPKG_INSTALLED=0 TEST_DPKG_VERSION= TEST_UID=0
    export TEST_FAIL_TOOL='' TEST_FAIL_MATCH='' TEST_FAIL_MESSAGE='Connection timed out' TEST_FAIL_STATUS=28
    export TEST_KERNEL=Linux TEST_ARCH=amd64
    : > "$TEST_CALLS"
    : > "$temp/bats-mode"

    cp "$BATS_TEST_DIRNAME/mock-command.sh" "$temp/bin/mock-command"
    chmod +x "$temp/bin/mock-command"
    for command in id dpkg dpkg-query curl rosdep ros2 uname sudo runuser getent apt-get locale-gen \
        add-apt-repository cc c++ cmake git vcs colcon; do
        ln -s mock-command "$temp/bin/$command"
    done

    export PATH="$temp/bin:$PATH"

    TEST_OS_VERSION=$(sed -n 's/^VERSION_ID=//p' "$temp/os-release" | tr -d '"')
    export TEST_OS_VERSION
    TEST_SCRIPT="$temp/${source_script##*/}"
    export TEST_SCRIPT

    sha=$(printf 'test repository package\n' | sha256sum)
    sha=${sha%% *}
    sed -E \
        -e "s|/etc/os-release|$temp/os-release|g" \
        -e "s|/etc/ros/rosdep/sources.list.d/20-default.list|$temp/rosdep-default.list|g" \
        -e "s|/etc/apt/sources.list.d/ros2.sources|$temp/ros2.sources|g" \
        -e "s|/tmp/get-ros2-source[.]|$temp/run.|g" \
        -e "s|/tmp/get-ros2[.]|$temp/run.|g" \
        -e "s|/opt/ros/|$temp/opt/ros/|g" \
        -e "s/REPO_CONFIG_SHA256=[a-f0-9]{64}/REPO_CONFIG_SHA256=$sha/g" \
        -e "s|PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin|PATH=$temp/bin:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin|g" \
        "$source_script" > "$TEST_SCRIPT"
}
