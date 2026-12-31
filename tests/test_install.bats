#!/usr/bin/env bats

setup() {
    source "$BATS_TEST_DIRNAME/bats-cli-helpers.bash"
    setup_cli_test "$BATS_TEST_DIRNAME/../install.sh"
}

@test "help displays usage and exits successfully" {
    export GET_ROS2_DISTRO=invalid GET_ROS2_VARIANT=invalid
    run sh "$TEST_SCRIPT" --help

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 installer"* ]]
    [[ "$output" == *"--dry-run"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "a missing option value exits with an argument error" {
    run sh "$TEST_SCRIPT" --distro

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: --distro requires a value"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "a missing variant value exits with an argument error" {
    run sh "$TEST_SCRIPT" --variant

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: --variant requires a value"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "an unknown option exits with an argument error" {
    run sh "$TEST_SCRIPT" --unknown

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: Unknown argument: --unknown"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "an unknown ROS distribution is rejected" {
    run sh "$TEST_SCRIPT" --distro rolling

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: The ROS 2 distribution must be humble, jazzy, or lyrical"* ]]
}

@test "an invalid variant is rejected" {
    run sh "$TEST_SCRIPT" --variant minimal

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT: The variant must be desktop or ros-base"* ]]
}

@test "command-line selections override invalid environment defaults" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=lyrical ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac
    GET_ROS2_DISTRO=invalid GET_ROS2_VARIANT=invalid
    export GET_ROS2_DISTRO GET_ROS2_VARIANT

    run sh "$TEST_SCRIPT" --dry-run --distro "$distro" --variant ros-base

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 $distro (ros-base)"* ]]
    [[ "$output" == *"ros-$distro-ros-base"* ]]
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

@test "invalid variant environment values fail before system detection" {
    GET_ROS2_VARIANT=invalid
    export GET_ROS2_VARIANT

    run sh "$TEST_SCRIPT" --dry-run

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT:"*"GET_ROS2_VARIANT"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "an empty variant option overrides the environment and is rejected" {
    GET_ROS2_VARIANT=ros-base
    export GET_ROS2_VARIANT

    run sh "$TEST_SCRIPT" --dry-run --variant ''

    [ "$status" -eq 2 ]
    [[ "$output" == *"ERROR E_ARGUMENT:"* ]]
    [ ! -s "$TEST_CALLS" ]
}

@test "an inherited ROS distribution does not select the installer distribution" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=lyrical ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac
    ROS_DISTRO=other
    export ROS_DISTRO

    run sh "$TEST_SCRIPT" --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 $distro (desktop)"* ]]
    [[ "$output" == *"ros-$distro-desktop"* ]]
}

@test "empty environment values use the installer defaults" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    export GET_ROS2_DISTRO='' GET_ROS2_VARIANT='' ROS_DISTRO=humble

    run sh -c 'cat "$1" | sh -s -- --dry-run' sh "$TEST_SCRIPT"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 lyrical (desktop)"* ]]
    [[ "$output" == *"ros-lyrical-desktop"* ]]
    ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
}

@test "an explicit distribution overrides an OS-incompatible environment value" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    export GET_ROS2_DISTRO=jazzy

    run sh -c 'cat "$1" | sh -s -- --dry-run --distro lyrical' sh "$TEST_SCRIPT"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 lyrical (desktop)"* ]]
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

@test "an empty distribution option overrides the environment and selects the default" {
    printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
    export GET_ROS2_DISTRO=lyrical

    run sh -c 'cat "$1" | sh -s -- --dry-run --distro ""' sh "$TEST_SCRIPT"

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 lyrical (desktop)"* ]]
    ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
}

@test "arm64 is accepted on supported Ubuntu releases" {
    TEST_ARCH=arm64
    export TEST_ARCH

    run sh "$TEST_SCRIPT" --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"/ arm64 "* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "environment selections work when the installer is piped to sh" {
    local spec version codename distro arch variant
    for spec in '22.04 jammy humble' '24.04 noble jazzy' '26.04 resolute lyrical'; do
        read -r version codename distro <<< "$spec"
        printf 'ID=ubuntu\nVERSION_ID=%s\nVERSION_CODENAME=%s\n' "$version" "$codename" > "$BATS_TEST_TMPDIR/os-release"
        for arch in amd64 arm64; do
            for variant in desktop ros-base; do
                TEST_ARCH=$arch GET_ROS2_DISTRO=$distro GET_ROS2_VARIANT=$variant
                export TEST_ARCH GET_ROS2_DISTRO GET_ROS2_VARIANT
                : > "$TEST_CALLS"

                run sh -c 'cat "$1" | sh -s -- --dry-run' sh "$TEST_SCRIPT"

                [ "$status" -eq 0 ]
                [[ "$output" == *"ROS 2 $distro ($variant)"* ]]
                [[ "$output" == *"ros-$distro-$variant"* ]]
                ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
            done
        done
    done
}

@test "confirmation and dry run cannot be enabled through environment variables" {
    GET_ROS2_YES=1 GET_ROS2_DRY_RUN=1
    export GET_ROS2_YES GET_ROS2_DRY_RUN

    run sh "$TEST_SCRIPT"

    [ "$status" -eq 5 ]
    [[ "$output" == *"ERROR E_CONFIRMATION:"* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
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
    TEST_ARCH=armhf
    export TEST_ARCH

    run sh "$TEST_SCRIPT" --yes

    [ "$status" -eq 3 ]
    [[ "$output" == *"ERROR E_ARCH: Unsupported CPU architecture: armhf."* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "a mismatched Ubuntu release and codename are rejected" {
    printf 'ID=ubuntu\nVERSION_ID=24.04\nVERSION_CODENAME=jammy\n' > "$BATS_TEST_TMPDIR/os-release"

    run sh "$TEST_SCRIPT" --yes

    [ "$status" -eq 3 ]
    [[ "$output" == *"ERROR E_OS: The OS version and codename do not match: 24.04 / jammy."* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
}

@test "dry run performs no APT commands or file changes" {
    run sh "$TEST_SCRIPT" --yes --dry-run

    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run completed."* ]]
    ! grep -Fq 'apt-get ' "$TEST_CALLS"
    ! grep -Fq 'curl ' "$TEST_CALLS"
    [ -z "$(find "$BATS_TEST_TMPDIR" -mindepth 1 -maxdepth 1 -name 'run.*' -print -quit)" ]
}

@test "the default ROS distribution is installed on supported Ubuntu releases" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=lyrical ;;
        *) skip "Unsupported test image: Ubuntu $TEST_OS_VERSION" ;;
    esac
    mkdir -p "$BATS_TEST_TMPDIR/opt/ros/$distro"
    printf 'export PATH="%s/bin:$PATH"\n' "$BATS_TEST_TMPDIR" \
        > "$BATS_TEST_TMPDIR/opt/ros/$distro/setup.sh"

    run sh "$TEST_SCRIPT" --yes --with-dev-tools

    [ "$status" -eq 0 ]
    [[ "$output" == *"ROS 2 $distro installation completed."* ]]
    grep -Fq "ros-$distro-desktop ros-dev-tools" "$TEST_CALLS"
    [[ "$output" == *"ROS 2 mock help"* ]]
}

@test "an APT update failure reports a diagnostic and preserves a detailed log" {
    TEST_FAIL_TOOL=apt-get
    TEST_FAIL_MATCH=update
    export TEST_FAIL_TOOL TEST_FAIL_MATCH

    run sh "$TEST_SCRIPT" --yes

    [ "$status" -eq 1 ]
    [[ "$output" == *"ERROR E_NETWORK: Update Ubuntu package indexes failed (exit code: 28)"* ]]
    log=$(sed -n 's/^Detailed log: //p' <<< "$output")
    [ -f "$log" ]
    grep -Fq "$TEST_FAIL_MESSAGE" "$log"
    ! grep -Fq "installation completed" <<< "$output"
}

@test "APT failure fixtures report exact diagnostics and stop without further changes" {
    case "$TEST_OS_VERSION" in
        22.04) distro=humble ;;
        24.04) distro=jazzy ;;
        26.04) distro=lyrical ;;
        *) echo "Unsupported test image: Ubuntu $TEST_OS_VERSION" >&2; return 1 ;;
    esac

    rm "$BATS_TEST_TMPDIR/bin/apt-get"
    cat > "$BATS_TEST_TMPDIR/bin/apt-get" <<'STUB'
#!/bin/sh
[ "$LC_ALL" = C ] && [ "$DEBIAN_FRONTEND" = noninteractive ] || exit 97
printf '%s\n' "$*" >> "$TEST_APT_CALLS"
printf '%s\n' "$TEST_ERROR" >&2
exit 100
STUB
    chmod +x "$BATS_TEST_TMPDIR/bin/apt-get"
    export TEST_APT_CALLS="$BATS_TEST_TMPDIR/apt-calls" TEST_ERROR
    local code raw hint expected log count=0
    while IFS=$'\t' read -r code raw hint; do
        [[ -n "$code" && "$code" != \#* ]] || continue
        TEST_ERROR=$raw
        hint=${hint//DISTRO/$distro}
        : > "$TEST_APT_CALLS"
        : > "$TEST_CALLS"

        run sh -c 'cat "$1" | sh -s -- --yes' sh "$TEST_SCRIPT"

        expected="[get-ros2] ERROR $code: Update Ubuntu package indexes failed (exit code: 100). $hint"
        [ "$status" -eq 1 ]
        grep -Fxq -- "$expected" <<< "$output"
        [ "$(wc -l < "$TEST_APT_CALLS")" -eq 1 ]
        grep -Fq 'APT::Update::Error-Mode=any' "$TEST_APT_CALLS"
        ! grep -Eq '^(curl|locale-gen|add-apt-repository|sudo) |^dpkg --install' "$TEST_CALLS"
        log=$(sed -n 's/^Detailed log: //p' <<< "$output")
        [ -f "$log" ]
        grep -Fxq -- "$raw" "$log"
        [ "$(stat -c %a "$log")" = 600 ]
        [ "$(find "${log%/*}" -mindepth 1 -maxdepth 1 | wc -l)" -eq 1 ]
        [[ "$output" != *"installation completed"* ]]
        count=$((count + 1))
    done < "$BATS_TEST_DIRNAME/fixtures/errors.tsv"
    [ "$count" -ge 14 ]
}
