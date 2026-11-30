#!/bin/sh
#: Name:        PreFlightChecks.sh
#: Purpose:     Verifies no existing ADT servers (autoscaler, webserver, or database) are currently active for the target region and build identifier.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       PreFlightChecks.sh [-h|--help]
#:
#: Parameters:
#:   None
#:
#: Environment:
#:   BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:
#: Dependencies:
#:   - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:   - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:   - ${BUILD_HOME}/services/server/ListServerIDs.sh
#:   - External binaries: echo, grep, cut, cat, pwd
#:
#: Exit Codes:
#:   0          No conflicting ADT servers are running
#:   1          Layout faults or missing configuration variables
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

# Extract region and build identifier configuration variables
build_identifier="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" BUILD_IDENTIFIER)"
region="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" REGION)"

if [ -z "${build_identifier}" ] || [ -z "${region}" ]
then
        /bin/echo "Missing required configuration (BUILD_IDENTIFIER or REGION)" >&2
        exit 1
fi

machine_types="as-${region}-${build_identifier} ws-${region}-${build_identifier} db-${region}-${build_identifier}"

for machine_type in ${machine_types}
do
        authorised="no"
        while [ "${authorised}" = "no" ]
        do
                set +e
                "${BUILD_HOME}/services/server/ListServerIDs.sh" "${machine_type}"
                list_status="$?"
                set -e

                if [ "${list_status}" -ne 1 ]
                then
                        status "#####################################################################################"
                        status "It seems like there is an ${machine_type} already running please close it down and rebuild"
                        status "#####################################################################################"
                        status "Press <enter> to try again (once the ${machine_type} I found is offline)"
                        read -r _
                else
                        authorised="yes"
                fi
        done
done

exit 0
