#!/bin/sh
#: Name:        InitialiseLongLastingConnection.sh
#: Purpose:     Configures persistent SSH client keepalive settings in ~/.ssh/config to prevent session timeouts during long-running deployments.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseLongLastingConnection.sh [-h|--help]
#:
#: Parameters:
#:   None
#:
#: Environment:
#:   BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:   HOME       Home directory of the executing user where .ssh/config is written
#:
#: Dependencies:
#:   - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:   - External binaries: echo, grep, cut, cat, pwd, mkdir, chmod
#:
#: Exit Codes:
#:   0          SSH client keepalive configuration written cleanly
#:   1          Layout faults or missing build-machine configuration
###################################################################################
# License Agreement:
# This file is part of The Wintersys Agile Deployment Toolkit.
# The Agile Deployment Toolkit is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
# The Agile Deployment Toolkit is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
# You should have received a copy of the GNU General Public License
# along with The Agile Deployment Toolkit.  If not, see <http://gnu.org>.
####################################################################################

# Exit immediately if any command exits with a non-zero status
set -e

# Render self-extracting help documentation when -h or --help is supplied
if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        /usr/bin/grep '^#:' "$0" | /usr/bin/cut -c 4-
        exit 0
fi

# Resolve the build-machine toolkit root directory from the server tracking file
if [ -r /home/buildhome.dat ]
then
        BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
else
        /bin/echo "Build root configuration file missing at /home/buildhome.dat" >&2
        exit 1
fi

# Verify BUILD_HOME is set and points to a valid directory
if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
        /bin/echo "Build-machine toolkit root directory not found at ${BUILD_HOME}" >&2
        exit 1
fi

if [ "$(/usr/bin/pwd)" != "${BUILD_HOME}" ]
then
        cd "${BUILD_HOME}"
fi

status () {
        "${BUILD_HOME}/helpers/services/LogStatusMessages.sh" "${1}"
}

if [ -z "${HOME}" ]
then
        /bin/echo "HOME environment variable is not set" >&2
        exit 1
fi

ssh_dir="${HOME}/.ssh"
ssh_config="${ssh_dir}/config"

if [ ! -d "${ssh_dir}" ]
then
        /bin/mkdir -p "${ssh_dir}"
        /bin/chmod 700 "${ssh_dir}"
fi

status "Configuring SSH keepalive settings in ${ssh_config}"

/bin/cat << 'EOF' > "${ssh_config}"
Host *
    ServerAliveInterval 240
    ServerAliveCountMax 2
EOF

/bin/chmod 600 "${ssh_config}"

exit 0
