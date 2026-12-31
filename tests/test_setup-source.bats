#!/usr/bin/env bats

setup() {
    source "$BATS_TEST_DIRNAME/bats-cli-helpers.bash"
    setup_cli_test "$BATS_TEST_DIRNAME/../setup-source.sh"
}

@test "help displays usage and the default distribution" {
    export GET_ROS2_DISTRO=invalid GET_ROS2_VARIANT=invalid
    run sh "$TEST_SCRIPT" --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 source-build environment setup"* ]]
    [[ "$output" == *"default: rolling"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "a missing option value exits with an argument error" {
    run sh "$TEST_SCRIPT" --distro

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: --distro requires a value"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "an explicitly empty ROS distribution is rejected" {
    run sh "$TEST_SCRIPT" --distro ''

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: The ROS 2 distribution must be rolling, humble, jazzy, or lyrical"* ]]
}

@test "an unsupported variant option is rejected" {
    run sh "$TEST_SCRIPT" --variant desktop

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: Unknown argument: --variant"* ]]
}

@test "an unsupported source distribution is rejected before system detection" {
    run sh "$TEST_SCRIPT" --distro invalid

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: The ROS 2 distribution must be rolling, humble, jazzy, or lyrical"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "an unsupported operating system is rejected before package changes" {
    TEST_KERNEL=Darwin
    export TEST_KERNEL

    run sh "$TEST_SCRIPT" --yes

    [ "$status" -eq 3 ]
    [[ "$output" == *"ERROR E_OS:"* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "an unsupported package architecture is rejected before package changes" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=rolling ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac
    TEST_ARCH=armhf
    export TEST_ARCH

    run sh "$TEST_SCRIPT" --yes --distro "$distro"

    [ "$status" -eq 3 ]
    [[ "$output" == *"ERROR E_ARCH: Unsupported CPU architecture: armhf."* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "Rolling is rejected on Ubuntu releases that require a stable distribution" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) skip 'Rolling is supported on Ubuntu 26.04' ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac

    run sh "$TEST_SCRIPT" --yes --distro rolling

    [ "$status" -eq 3 ]
    [[ "$output" == *"ERROR E_DISTRO:"* ]]
    [[ "$output" == *"explicitly select --distro $distro"* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "a command-line distribution overrides an invalid environment value" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=rolling ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac
    GET_ROS2_DISTRO=invalid
    export GET_ROS2_DISTRO

    run sh "$TEST_SCRIPT" --dry-run --distro "$distro"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 $distro source-build environment"* ]]
    [[ "$output" == *"rosdep update --rosdistro $distro"* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "invalid distribution environment values fail before system detection" {
    local value
    for value in invalid 'lyrical '; do
        GET_ROS2_DISTRO=$value
        export GET_ROS2_DISTRO

        run sh "$TEST_SCRIPT" --dry-run

        [ "$status" -eq 2 ]
        [[ "$output" == *"ERROR E_ARGUMENT:"*"GET_ROS2_DISTRO"* ]]
        [ ! -s "$TEST_CALLS" ]
    done
}

@test "an empty distribution option overrides the environment and is rejected" {
    GET_ROS2_DISTRO=rolling
    export GET_ROS2_DISTRO

    run sh "$TEST_SCRIPT" --dry-run --distro ''

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT:"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "source setup ignores binary variant environment configuration" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    export GET_ROS2_VARIANT=invalid

    run sh -c 'cat "$1" | sh -s -- --dry-run' sh "$TEST_SCRIPT"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 rolling source-build environment"* ]]
    ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
}

@test "empty environment values and an inherited ROS distribution use Rolling by default" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    export GET_ROS2_DISTRO='' GET_ROS2_VARIANT='' ROS_DISTRO=humble

    run sh -c 'cat "$1" | sh -s -- --dry-run' sh "$TEST_SCRIPT"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 rolling source-build environment"* ]]
    [[ "$output" == *"rosdep update --rosdistro rolling"* ]]
    ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
}

@test "an empty distribution environment requires an explicit stable distribution on older Ubuntu" {
    local spec version codename distro
    export GET_ROS2_DISTRO=''
    for spec in '22.04 jammy humble' '24.04 noble jazzy'; do
        read -r version codename distro <<< "$spec"
        printf 'ID=ubuntu\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$version" "$codename" > "$BATS_TEST_TMPDIR/os-release"
        : > "$TEST_CALLS"

        run sh -c 'cat "$1" | sh -s -- --dry-run' sh "$TEST_SCRIPT"

        [ "$status" -eq 3 ]
        [[ "$output" == *"ERROR E_DISTRO:"*"--distro $distro"* ]]
        ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
    done
}

@test "an explicit distribution overrides an OS-incompatible environment value" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    export GET_ROS2_DISTRO=jazzy

    run sh -c 'cat "$1" | sh -s -- --dry-run --distro rolling' sh "$TEST_SCRIPT"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 rolling source-build environment"* ]]
    ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
}

@test "an OS-incompatible environment distribution is rejected" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    export GET_ROS2_DISTRO=humble

    run sh -c 'cat "$1" | sh -s -- --dry-run' sh "$TEST_SCRIPT"

    [ "$status" -eq 3 ]
    [[ "$output" == *"ERROR E_DISTRO:"* ]]
    ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
}

@test "arm64 is accepted on supported Ubuntu releases" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=rolling ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac
    TEST_ARCH=arm64
    export TEST_ARCH

    run sh "$TEST_SCRIPT" --dry-run --distro "$distro"

    [ "$status" -eq 0 ]
    [[ "$output" == *"/ arm64 "* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "environment distribution selection works when source setup is piped to sh" {
    local spec version codename distro arch
    for spec in '22.04 jammy humble' '24.04 noble jazzy' '26.04 resolute lyrical' '26.04 resolute rolling'; do
        read -r version codename distro <<< "$spec"
        printf 'ID=ubuntu\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$version" "$codename" > "$BATS_TEST_TMPDIR/os-release"
        for arch in amd64 arm64; do
            TEST_ARCH=$arch GET_ROS2_DISTRO=$distro GET_ROS2_VARIANT=ros-base
            export TEST_ARCH GET_ROS2_DISTRO GET_ROS2_VARIANT
            : > "$TEST_CALLS"

            run sh -c 'cat "$1" | sh -s -- --dry-run' sh "$TEST_SCRIPT"

            [ "$status" -eq 0 ]
            [[ "$output" == *"ROS 2 $distro source-build environment"* ]]
            [[ "$output" == *"rosdep update --rosdistro $distro"* ]]
            ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
        done
    done
}

@test "confirmation and dry run cannot be enabled through environment variables" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=rolling ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac
    GET_ROS2_YES=1 GET_ROS2_DRY_RUN=1
    export GET_ROS2_YES GET_ROS2_DRY_RUN

    run sh "$TEST_SCRIPT" --distro "$distro"

    [ "$status" -eq 5 ]
    [[ "$output" == *"ERROR E_CONFIRMATION:"* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "piped yes is not accepted as terminal confirmation" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=rolling ;;
        *) skip "Unsupported test image: Ubuntu $TEST_OS_VERSION" ;;
    esac

    run sh -c 'printf "yes\n" | sh "$1" --distro "$2"' sh "$TEST_SCRIPT" "$distro"

    [ "$status" -eq 5 ]
    [[ "$output" == *"ERROR E_CONFIRMATION:"* ]]
    ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
}

@test "dry run performs no APT or rosdep changes" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=lyrical ;;
        *) skip "Unsupported test image: Ubuntu $TEST_OS_VERSION" ;;
    esac

    run sh "$TEST_SCRIPT" --distro "$distro" --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run completed."* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
    ! grep -Fq 'rosdep ' "$TEST_CALLS"
    [ -z "$(find "$BATS_TEST_TMPDIR" -mindepth 1 -maxdepth 1 -name 'run.*' -print -quit)" ]
}

@test "sudo through an inconsistent user identity is rejected" {
    SUDO_USER=developer
    SUDO_UID=999
    export SUDO_USER SUDO_UID
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=rolling ;;
        *) skip "Unsupported test image: Ubuntu $TEST_OS_VERSION" ;;
    esac

    run sh "$TEST_SCRIPT" --yes --distro "$distro"

    [ "$status" -eq 4 ]
    [[ "$output" == *"ERROR E_USER:"*"sudo user identity is inconsistent"* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "the explicitly selected stable development environment is prepared on supported Ubuntu" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=lyrical ;;
        *) skip "Unsupported test image: Ubuntu $TEST_OS_VERSION" ;;
    esac

    run sh "$TEST_SCRIPT" --yes --distro "$distro"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 $distro source-build environment setup completed."* ]]
    grep -Fq "rosdep update --rosdistro $distro" "$TEST_CALLS"
    grep -Fq 'locale-gen en_US.UTF-8' "$TEST_CALLS"
    ! grep -Fq 'colcon build' "$TEST_CALLS"
    [ -f "$HOME/rosdep-cache" ]
}

@test "a matching repository package and source are reused" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    printf 'Suites: resolute\n' > "$BATS_TEST_TMPDIR/ros2.sources"
    export TEST_DPKG_INSTALLED=1 TEST_DPKG_VERSION=1.3.0~resolute

    run sh "$TEST_SCRIPT" --yes --distro rolling

    [ "$status" -eq 0 ]
    [[ "$output" == *"Using the installed ros2-apt-source package for this Ubuntu release."* ]]
    ! grep -Eq '^(curl|dpkg --install) ' "$TEST_CALLS"
}

@test "Ubuntu 26.04 defaults to preparing the Rolling environment" {
    [ "$TEST_OS_VERSION" = 26.04 ] || skip "ROS 2 Rolling is supported by this setup on Ubuntu 26.04"

    run sh "$TEST_SCRIPT" --yes

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 rolling source-build environment setup completed."* ]]
    [[ "$output" == *"Rolling tracks ongoing development"* ]]
    grep -Fq 'rosdep update --rosdistro rolling' "$TEST_CALLS"
    [[ "$output" == *"ros2_rolling"* ]]
}

@test "an APT update failure reports a diagnostic and preserves a detailed log" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=lyrical ;;
        *) skip "Unsupported test image: Ubuntu $TEST_OS_VERSION" ;;
    esac
    TEST_FAIL_TOOL=apt-get
    TEST_FAIL_MATCH=update
    export TEST_FAIL_TOOL TEST_FAIL_MATCH

    run sh "$TEST_SCRIPT" --yes --distro "$distro"

    [ "$status" -eq 1 ]
    [[ "$output" == *"ERROR E_NETWORK: Update Ubuntu package indexes failed (exit code: 28)"* ]]
    log=$(sed -n 's/^Detailed log: //p' <<< "$output")
    [ -f "$log" ]
    grep -Fq "$TEST_FAIL_MESSAGE" "$log"
    ! grep -Fq "source-build environment setup completed" <<< "$output"
}

@test "a truncated source setup script cannot execute" {
    sed '$d' "$TEST_SCRIPT" > "$BATS_TEST_TMPDIR/truncated.sh"

    run sh "$BATS_TEST_TMPDIR/truncated.sh" --yes

    [ "$status" -eq 2 ]
    [ ! -s "$TEST_CALLS" ]
}

@test "source setup reports tool failures and stops" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    local spec tool match code
    for spec in 'curl --output E_NETWORK' 'rosdep init E_ROSDEP' 'rosdep update E_ROSDEP' 'vcs --version E_TOOLS'; do
        read -r tool match code <<< "$spec"
        export TEST_FAIL_TOOL=$tool TEST_FAIL_MATCH=$match
        TEST_FAIL_MESSAGE='test tool failure'
        if [[ $tool == curl ]]; then TEST_FAIL_MESSAGE='Connection timed out'; fi
        export TEST_FAIL_MESSAGE
        : > "$TEST_CALLS"

        run sh "$TEST_SCRIPT" --yes --distro rolling

        [ "$status" -eq 1 ]
        [[ "$output" == *"ERROR $code:"* ]]
        [[ "$output" != *"source-build environment setup completed"* ]]
        log=$(sed -n 's/^Detailed log: //p' <<< "$output")
        [ -f "$log" ]
        [ "$(stat -c %a "$log")" = 600 ]
    done
}

@test "APT failure fixtures report exact source-setup diagnostics and stop" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=rolling ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac

    TEST_FAIL_TOOL=apt-get
    TEST_FAIL_MATCH=update
    export TEST_FAIL_TOOL TEST_FAIL_MATCH TEST_FAIL_MESSAGE
    local code raw hint expected log count=0
    while IFS=$'\t' read -r code raw hint; do
        [[ -n "$code" && "$code" != \#* ]] || continue
        TEST_FAIL_MESSAGE=$raw
        if [ "$code" = E_REMOVAL_REQUIRED ]; then
            hint='Setup stopped because it would remove existing packages. Review the APT output, held packages, and Ubuntu updates before retrying.'
        fi
        : > "$TEST_CALLS"

        run sh "$TEST_SCRIPT" --yes --distro "$distro"

        expected="[get-ros2-source] ERROR $code: Update Ubuntu package indexes failed (exit code: 28). $hint"
        [ "$status" -eq 1 ]
        grep -Fxq -- "$expected" <<< "$output"
        [ "$(grep -c '^apt-get ' "$TEST_CALLS")" -eq 1 ]
        ! grep -Fq 'rosdep update' "$TEST_CALLS"
        log=$(sed -n 's/^Detailed log: //p' <<< "$output")
        [ -f "$log" ]
        grep -Fxq -- "$raw" "$log"
        [ "$(stat -c %a "$log")" = 600 ]
        [[ "$output" != *"source-build environment setup completed"* ]]
        count=$((count + 1))
    done < "$BATS_TEST_DIRNAME/fixtures/errors.tsv"
    [ "$count" -ge 14 ]
}
