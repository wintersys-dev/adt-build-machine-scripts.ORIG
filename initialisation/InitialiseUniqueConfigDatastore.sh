#!/bin/sh
#: Name:        InitialiseUniqueConfigDatastore
#: Purpose:     Creates a unique S3 configuration bucket for the active build cycle and logs its bucket URI.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseUniqueConfigDatastore [-h|--help]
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
#:   - ${BUILD_HOME}/services/datastore/operations/MountDatastore.sh
#:   - External binaries: echo, grep, cut, cat, pwd, sed, fold, head, tr
#:
#: Exit Codes:
#:   0          Configuration bucket mounted and verified cleanly
#:   1          Layout faults, missing configuration variables, or MountDatastore.sh failure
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

# Extract website, build identifier, and server user configuration variables
website_url="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" WEBSITE_URL)"
build_identifier="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" BUILD_IDENTIFIER)"
server_user="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" SERVER_USER)"

if [ -z "${website_url}" ] || [ -z "${build_identifier}" ] || [ -z "${server_user}" ]
then
        /bin/echo "Missing required configuration (WEBSITE_URL, BUILD_IDENTIFIER, or SERVER_USER)" >&2
        exit 1
fi

website_bucket="$(/bin/echo "${website_url}" | /bin/sed 's|\.|\\-|g')"
identifier="$(/bin/echo "${server_user}" | /usr/bin/fold -w 4 | /usr/bin/head -n 1 | /usr/bin/tr '[:upper:]' '[:lower:]')"

status "Creating a new configuration bucket for build (${build_identifier})"
"${BUILD_HOME}/services/datastore/operations/MountDatastore.sh" "config" "local"

status "New configuration bucket is located at: (s3://${website_bucket}-config-${identifier}) for you"

exit 0
