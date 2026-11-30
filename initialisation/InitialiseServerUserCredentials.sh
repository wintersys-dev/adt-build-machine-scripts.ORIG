#!/bin/sh
#: Name:        InitialiseServerUserCredentials
#: Purpose:     Generates or restores bespoke server user credentials for the deployment and persists them to runtime storage and environment configuration.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseServerUserCredentials [-h|--help]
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
#:   - ${BUILD_HOME}/helpers/services/SetVariableValue.sh
#:   - External binaries: echo, grep, cut, cat, pwd, mkdir, chmod, awk, openssl, tr
#:
#: Exit Codes:
#:   0          Server user credentials initialised and stored cleanly
#:   1          Layout faults, missing configuration variables, or credential generation failure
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

# Extract deployment and snapshot configuration variables
build_identifier="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" BUILD_IDENTIFIER)"
cloudhost="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" CLOUDHOST)"
region="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" REGION)"
build_from_snapshot="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" BUILD_FROM_SNAPSHOT)"
website_url="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" WEBSITE_URL)"

if [ -z "${cloudhost}" ] || [ -z "${build_identifier}" ]
then
        /bin/echo "Missing required configuration (CLOUDHOST or BUILD_IDENTIFIER)" >&2
        exit 1
fi

snapshot_creds="${BUILD_HOME}/runtime/wholemachinesnapshots/${website_url}/snapshots/credentials.dat"

# Reuse existing snapshot credentials or generate fresh random server user credentials
if [ "${build_from_snapshot}" = "1" ] && [ -f "${snapshot_creds}" ]
then
        status "Building from whole machine snapshots, server username and server password set to already existing values"
        server_user="$(/bin/grep '^USERNAME:' "${snapshot_creds}" | /usr/bin/awk -F':' '{print $NF}')"
        server_user_password="$(/bin/grep '^PASSWORD:' "${snapshot_creds}" | /usr/bin/awk -F':' '{print $NF}')"
else
        status "Performing a regular build (not from whole machine snapshots), server username and server password being freshly generated"
        server_user="X$(/usr/bin/openssl rand -base64 32 | /usr/bin/tr -cd 'a-zA-Z0-9' | /usr/bin/cut -b 1-18)X"
        server_user_password="$(/usr/bin/openssl rand -base64 32 | /usr/bin/tr -cd 'a-zA-Z0-9' | /usr/bin/cut -b 1-18)"
fi

if [ -z "${server_user}" ] || [ -z "${server_user_password}" ]
then
        /bin/echo "Failed to resolve or generate valid SERVER_USER / SERVER_USER_PASSWORD" >&2
        exit 1
fi

runtime_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}"
credentials_dir="${runtime_dir}/credentials"

if [ ! -d "${credentials_dir}" ]
then
        /bin/mkdir -p "${credentials_dir}"
fi

/bin/echo "${server_user}" > "${credentials_dir}/SERVERUSER"
/bin/echo "${server_user_password}" > "${credentials_dir}/SERVERUSERPASSWORD"
/bin/chmod 600 "${credentials_dir}/SERVERUSER" "${credentials_dir}/SERVERUSERPASSWORD"

"${BUILD_HOME}/helpers/services/SetVariableValue.sh" "SERVER_USER=${server_user}"
"${BUILD_HOME}/helpers/services/SetVariableValue.sh" "SERVER_USER_PASSWORD=${server_user_password}"

/bin/echo "${region}" > "${runtime_dir}/CURRENTREGION"

exit 0
