#!/bin/sh
#: Name:        InitialiseCompatibilityChecks.sh
#: Purpose:     Validates that the build machine meets architecture (64-bit) and privilege (root) prerequisites.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseCompatibilityChecks.sh [-h|--help]
#:
#: Parameters:
#:   None
#:
#: Environment:
#:   BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:
#: Dependencies:
#:   - ${BUILD_HOME}/helpers/services/LogInitialStatusMessages.sh
#:   - External binaries: echo, grep, cut, cat, pwd, dpkg, id, touch
#:
#: Exit Codes:
#:   0          All build-machine architecture and privilege checks passed
#:   1          Layout faults, unsupported 32-bit architecture, or non-root execution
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
        "${BUILD_HOME}/helpers/services/LogInitialStatusMessages.sh" "${1}"
}

# Check that the host is 64-bit
arch="$(/usr/bin/dpkg --print-architecture)"
if [ "${arch}" = "i386" ]
then
        status "############################################################################################################"
        status "Darn it. This script requires a 64 bit machine to run on. I have to exit. If you don't have a 64 bit machine"
        status "To build on of your own, you can spin one up in the cloud (ubuntu 20.04 and up) or (debian 10 and up ) and use that as your build machine to deploy from"
        status "############################################################################################################"
        /bin/touch /tmp/END_IT_ALL
        exit 1
fi

# Check that the script is running with root privileges
user_id="$(/usr/bin/id -u)"
if [ "${user_id}" != "0" ]
then
        status ""
        status ""
        status "###################################################################################################################################"
        status "You need to run this script either directly as root or with the sudo command as it needs to make some installations to your machine"
        status "If this is a problem and you don't want stuff installed on your machine, I recommend that you spin up a dedicated build machine"
        status "in the cloud for dedicated use when building/deploying with this toolkit (ubuntu 20.04 and up or debian 10 and up) are suitable build machines to use"
        status "###################################################################################################################################"
        /bin/touch /tmp/END_IT_ALL
        exit 1
fi

exit 0
