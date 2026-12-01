#!/bin/sh
#: Name:        GetFromDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and retrieves a specific object from the primary datastore.
#: Author:      Peter Winter
#: Date:        01/12/2026
#: Version:     1.1
#:
#: Usage:       GetFromDatastore.sh <bucket_type> <file_to_get> <destination> [additional_specifier]
#:              GetFromDatastore.sh [-h|--help]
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
#set -x
set -e

# Render self-extracting help documentation when -h or --help is supplied
if [ "${1}" = "-h" ] || [ "${1}" = "--help" ]
then
        /usr/bin/grep '^#:' "$0" | /usr/bin/cut -c 4-
        exit 0
fi

# Resolve the toolkit root directory from the system tracking file
if [ -r /home/buildhome.dat ]
then
        BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
else
        /bin/echo "Application root configuration file missing at /home/buildhome.dat" >&2
        exit 1
fi

# Route status log entries to the centralized logging utility
status()
{
        "${BUILD_HOME}/helpers/services/LogStatusMessages.sh" "${1}"  "${2}" 2>/dev/null
}

# Validate mandatory positional parameters
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ]
then
        status "Error: 3 required arguments (<bucket_type> <file_to_get> <destination>) and 1 optional argument ([additional_specifier]) expected."
        exit 1
fi

bucket_type="${1}"
file_to_get="${2}"
destination="${3}"
additional_specifier="${4}"

cache_script="${BUILD_HOME}/services/datastore/operations/DatastoreCache.sh"

# Serve fresh cached object immediately if available
if [ -x "${cache_script}" ] && [ -d "${destination}" ]
then
        if "${cache_script}" get "${bucket_type}" "${file_to_get}" "${destination}" "${additional_specifier}"
        then
                exit 0
        fi
fi

# Retrieve required deployment context variables
WEBSITE_URL="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" WEBSITE_URL)"
DNS_CHOICE="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" DNS_CHOICE)"
SSL_GENERATION_SERVICE="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" SSL_GENERATION_SERVICE)"
SERVER_USER="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" SERVER_USER)"

if [ -z "${WEBSITE_URL}" ]
then
        status "Error: Failed to fetch required context variable WEBSITE_URL."
        exit 1
fi

TOKEN="$(/bin/echo "${SERVER_USER}" | /usr/bin/fold -w 4 | /usr/bin/head -n 1 | /usr/bin/tr '[:upper:]' '[:lower:]')"

resolver_script="${BUILD_HOME}/services/datastore/operations/ResolveBucketName.sh"
if [ ! -f "${resolver_script}" ] || [ ! -x "${resolver_script}" ]
then
        status "Error: Bucket resolver script missing or not executable at ${resolver_script}"
        exit 1
fi

active_bucket="$("${resolver_script}" "${bucket_type}" "${additional_specifier}")"

# Resolve the active datastore tool from software.dat and validate its object retrieval driver
software_file="${BUILD_HOME}/configuration/software.dat"
if [ ! -r "${software_file}" ]
then
        status "Error: Software configuration file missing or unreadable at ${software_file}"
        exit 1
fi

datastore_tool="$(/usr/bin/grep "^DATASTORETOOL:" "${software_file}" | /usr/bin/awk -F':' '{print $2}' || true)"
if [ -z "${datastore_tool}" ]
then
        status "Error: DATASTORETOOL is not defined in ${software_file}"
        exit 1
fi

get_object_driver="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformGetFromDatastore.sh"
if [ ! -f "${get_object_driver}" ] || [ ! -x "${get_object_driver}" ]
then
        status "Error: Datastore object retrieval driver missing or not executable at ${get_object_driver}"
        exit 1
fi

target_object="${active_bucket}/${file_to_get}"

status "Retrieving datastore object '${target_object}' to '${destination}'..." "no"
set +e
"${get_object_driver}" "${target_object}" "${destination}"
driver_rc=$?
set -e

if [ "${driver_rc}" -ne 0 ]
then
        # Stale-if-error fallback: serve expired cached copy if S3 is temporarily unreachable
        if [ -x "${cache_script}" ] && [ -d "${destination}" ] && "${cache_script}" stale-get "${bucket_type}" "${file_to_get}" "${destination}" "${additional_specifier}"
        then
                exit 0
        fi
        exit "${driver_rc}"
fi

# Update local cache after successful S3 download
if [ -x "${cache_script}" ]
then
        if [ -d "${destination}" ]
        then
                fetched_file="${destination}/$(/usr/bin/basename "${file_to_get}")"
        else
                fetched_file="${destination}"
        fi
        "${cache_script}" set "${bucket_type}" "${file_to_get}" "${fetched_file}" "${additional_specifier}" || true
fi

status "Success! Completed datastore object retrieval for '${target_object}'." "no"
exit 0




