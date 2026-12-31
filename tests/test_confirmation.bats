#!/usr/bin/env bats

setup() {
    source "$BATS_TEST_DIRNAME/bats-cli-helpers.bash"
}

check_confirmations() {
    command -v expect >/dev/null || skip "Expect is required for terminal confirmation tests"
    local source_script=$1 completion=$2 base=$BATS_TEST_TMPDIR original_path=$PATH
    local shell answer
    for shell in /bin/dash /bin/bash; do
        for answer in y yes no empty invalid eof; do
            export BATS_TEST_TMPDIR="$base/${shell##*/}-$answer"
            export PATH=$original_path
            setup_cli_test "$source_script"
            printf 'ID=ubuntu\nVERSION_ID=26.04\nVERSION_CODENAME=resolute\n' > "$BATS_TEST_TMPDIR/os-release"
            mkdir -p "$BATS_TEST_TMPDIR/opt/ros/lyrical"
            printf 'export PATH="%s/bin:$PATH"\n' "$BATS_TEST_TMPDIR" \
                > "$BATS_TEST_TMPDIR/opt/ros/lyrical/setup.sh"
            sed "s/{installation completed[.]}/{$completion}/" "$BATS_TEST_DIRNAME/confirm.exp" \
                > "$BATS_TEST_TMPDIR/confirm.exp"

            run timeout 30s setsid --wait expect "$BATS_TEST_TMPDIR/confirm.exp" \
                "$BATS_TEST_TMPDIR" "$TEST_SCRIPT" "$shell" "$answer"

            [ "$status" -eq 0 ]
            if [[ $answer == y || $answer == yes ]]; then
                grep -Fq 'apt-get ' "$TEST_CALLS"
            else
                ! grep -Ev '^(uname|dpkg) ' "$TEST_CALLS"
            fi
        done
    done
}

@test "installer confirmation uses the controlling terminal" {
    check_confirmations "${TEST_INSTALLER_SOURCE:-$BATS_TEST_DIRNAME/../install.sh}" 'installation completed.'
}

@test "source setup confirmation uses the controlling terminal" {
    check_confirmations "$BATS_TEST_DIRNAME/../setup-source.sh" 'source-build environment setup completed.'
}
