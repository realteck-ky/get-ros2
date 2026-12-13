# Platform table, read by build.sh only (never at runtime).
#
# Row kinds (fields are single-space separated):
#   os_row <id> <display name> <pkg mgr>
#       One row per supported operating system family. <id> is matched
#       against ID from /etc/os-release. <pkg mgr> selects the adapter
#       under scripts/pkgmgr/<pkg mgr>/ that the generated pkg_* dispatch
#       routes to; build.sh only accepts names listed in PLATFORM_PKG_MGRS.
#   platform_row <id> <version> <distro> <codename> <bootstrap sha256> supported [rolling]
#       One row per supported OS release. <version> is matched against
#       VERSION_ID; <distro> is the ROS 2 release whose packages are built
#       for it; <codename> is cross-checked against VERSION_CODENAME;
#       <sha256> verifies the ros-<id>-apt-source bootstrap package pinned
#       in config/bootstrap.sh. The optional rolling flag marks the release
#       that also hosts the Rolling source-build target.
#   platform_row <id> <version> - - - eol <end-of-life message>
#       Retired releases: the installer names the successor instead of
#       falling through to the generic unsupported-version message.
#   arch_row <id> <arch>...
#       CPU architectures accepted for <id>, in display order.
#
# Values must not contain a single quote, a double quote, or a backslash
# (build.sh refuses them: they would break the generated shell).
#
# Adding a release: append one supported row (and convert a retired one to
# eol); the detection table, the unsupported-version message, and the
# Windows/WSL guidance line update automatically.

# --------------------------------------------------------------------------
# os_row <id>  <display>  <pkg mgr>
# --------------------------------------------------------------------------
os_row  ubuntu  Ubuntu  apt

# --------------------------------------------------------------------------
# platform_row <id>  <version>  <distro>  <codename>  <bootstrap sha256>  <status> [rolling]
# --------------------------------------------------------------------------
platform_row  ubuntu  22.04  humble   jammy     110b9a462d55252decb8b7c816f61c2ba0d9890ce5fb93ac504e97cae5860d76  supported
platform_row  ubuntu  24.04  jazzy    noble     f31d84adf5054c7d60ded0e82c0f776a77ea33af53d08f40b9ad7c94cca55296  supported
platform_row  ubuntu  26.04  lyrical  resolute  e70bc980395f4a3b366b9c5e7f8f9b4d63a4064fb115f6ff3bc52f7faa02ef69  supported  rolling

# Retired releases keep a row so the installer names the successor:
platform_row  ubuntu  20.04  -  -  -  eol  ROS 2 Foxy for Ubuntu 20.04 has reached end of life. Upgrade to a supported Ubuntu LTS release before running this installer.

# --------------------------------------------------------------------------
# arch_row <id>  <arch>...
# --------------------------------------------------------------------------
arch_row  ubuntu  amd64  arm64
