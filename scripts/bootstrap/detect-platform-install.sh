detect_platform() {
    KERNEL=$(uname -s) || die E_DETECTION 'Unable to detect the operating system.' 3
    case "$KERNEL" in
        Linux) ;;
        Darwin)
            die E_OS 'Automatic installation on macOS is not supported. Follow the official source build instructions: https://docs.ros.org/en/rolling/Installation/Alternatives/macOS-Development-Setup.html' 3 ;;
        MINGW*|MSYS*|CYGWIN*|Windows*)
            die E_OS 'On Windows, install Ubuntu 22.04, 24.04, or 26.04 on WSL 2 and run this script inside Ubuntu. For native Windows installation, see: https://docs.ros.org/en/rolling/Installation.html' 3 ;;
        *) die E_OS "Unsupported operating system: $KERNEL. See https://docs.ros.org/en/rolling/Installation.html" 3 ;;
    esac
    [ -r /etc/os-release ] || die E_OS 'Cannot detect the Linux distribution because /etc/os-release is missing or unreadable.' 3
    # os-release is a system-owned shell-compatible file, not a remote input.
    ID='' VERSION_ID='' VERSION_CODENAME='' UBUNTU_CODENAME='' PRETTY_NAME=''
    # shellcheck disable=SC1091
    . /etc/os-release
    [ "$ID" = ubuntu ] || die E_OS "Unsupported distribution: ${PRETTY_NAME:-$ID}. This installer uses official Ubuntu LTS deb packages and does not support Debian, RHEL-based distributions, or Ubuntu derivatives. Official instructions: https://docs.ros.org/en/rolling/Installation.html" 3
    case "$VERSION_ID" in
        22.04)
            EXPECTED_DISTRO=humble; CODENAME=jammy
            BOOTSTRAP_SHA256=110b9a462d55252decb8b7c816f61c2ba0d9890ce5fb93ac504e97cae5860d76 ;;
        24.04)
            EXPECTED_DISTRO=jazzy; CODENAME=noble
            BOOTSTRAP_SHA256=f31d84adf5054c7d60ded0e82c0f776a77ea33af53d08f40b9ad7c94cca55296 ;;
        26.04)
            EXPECTED_DISTRO=lyrical; CODENAME=resolute
            BOOTSTRAP_SHA256=e70bc980395f4a3b366b9c5e7f8f9b4d63a4064fb115f6ff3bc52f7faa02ef69 ;;
        20.04) die E_OS 'ROS 2 Foxy for Ubuntu 20.04 has reached end of life. Upgrade to a supported Ubuntu LTS release before running this installer.' 3 ;;
        *) die E_OS "Ubuntu $VERSION_ID is not supported. Use Ubuntu 22.04, 24.04, or 26.04." 3 ;;
    esac
    RELEASE_CODENAME=${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}
    [ -z "$RELEASE_CODENAME" ] || [ "$RELEASE_CODENAME" = "$CODENAME" ] ||
        die E_OS "The OS version and codename do not match: $VERSION_ID / $RELEASE_CODENAME. Check the state of your OS upgrade." 3
    if [ -z "$DISTRO" ]; then DISTRO=$EXPECTED_DISTRO; fi
    [ "$DISTRO" = "$EXPECTED_DISTRO" ] ||
        die E_DISTRO "Use --distro $EXPECTED_DISTRO or GET_ROS2_DISTRO=$EXPECTED_DISTRO on Ubuntu $VERSION_ID. The $DISTRO packages are not built for this OS release." 3
    command -v apt-get >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'apt-get was not found. Run this installer in a standard Ubuntu environment.' 3
    command -v dpkg >/dev/null 2>&1 || die E_PACKAGE_MANAGER 'dpkg was not found. Run this installer in a standard Ubuntu environment.' 3
    ARCH=$(dpkg --print-architecture) || die E_DETECTION 'Unable to detect the package architecture.' 3
    case "$ARCH" in
        amd64|arm64) ;;
        *) die E_ARCH "Unsupported CPU architecture: $ARCH. A 64-bit Ubuntu installation (amd64 or arm64) is required." 3 ;;
    esac
    say "Detected: Ubuntu $VERSION_ID ($CODENAME) / $ARCH → ROS 2 $DISTRO ($VARIANT)"
    if [ -n "${ROS_DISTRO:-}" ] && [ "$ROS_DISTRO" != "$DISTRO" ]; then
        say "Note: ROS $ROS_DISTRO is already loaded in this shell. After installation, open a new shell and load $DISTRO."
    fi
}
