# ROS 2 distribution table, read by build.sh only (never at runtime).
#
# Row order defines display order in generated messages. Rows marked
# install appear in the install.sh --distro whitelist; rows marked source
# appear in setup-source.sh's.
#
# distro_row <name> [install] [source]
#   A supported ROS 2 distribution and which entry points accept it.
#
# distro_tools <case pattern> <package>...
#   Per-distro apt packages installed on top of the shared source-build
#   prerequisites by setup-source.sh. The pattern is a shell case pattern
#   (letters, digits, dash, underscore, and | only). Every distribution in
#   the source whitelist must match exactly one row.
#
# skip_keys <case pattern> <rosdep key>...
#   Keys passed to rosdep --skip-keys in the printed next-steps recipe.
#   Every distribution in the source whitelist must match exactly one row.

# name     modes
distro_row  rolling  source
distro_row  humble   install source
distro_row  jazzy    install source
distro_row  lyrical  install source

distro_tools humble python3-flake8-docstrings python3-flake8-blind-except python3-flake8-builtins python3-flake8-class-newline python3-flake8-comprehensions python3-flake8-deprecated python3-flake8-import-order python3-flake8-quotes python3-pytest-repeat python3-pytest-rerunfailures
distro_tools jazzy python3-mypy python3-pytest python3-pytest-mock python3-pytest-repeat python3-pytest-rerunfailures python3-pytest-runner python3-pytest-timeout python3-flake8-blind-except python3-flake8-class-newline python3-flake8-deprecated
distro_tools lyrical|rolling python3-mypy python3-pytest python3-pytest-mock python3-pytest-repeat python3-pytest-rerunfailures python3-pytest-runner python3-pytest-timeout

# pattern          rosdep keys
skip_keys  humble          fastcdr rti-connext-dds-6.0.1 urdfdom_headers
skip_keys  jazzy           fastcdr rti-connext-dds-6.0.1 urdfdom_headers
skip_keys  lyrical|rolling  fastcdr rti-connext-dds-7.7.0 urdfdom_headers
