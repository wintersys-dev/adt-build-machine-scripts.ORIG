#!/bin/sh
#: Name:        ListFromDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and lists a specific object or path from the primary datastore.
#: Author:      Peter Winter
#: Date:        01/12/2026
#: Version:     1.1
#:
#: Usage:       ListFromDatastore.sh <bucket_type> <file_to_list> [additional_specifier]
#:              ListFromDatastore.sh [-h|--help]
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
if [ -z "${1}" ] || [ -z "${2}" ]
then
        status "Error: 2 required arguments (<bucket_type> <file_to_list>) and 1 optional argument ([additional_specifier]) expected."
        exit 1
fi

bucket_type="${1}"
file_to_list="${2}"
additional_specifier="${3}"

# Reset target subpath to empty when "root" is requested
if [ "${file_to_list}" = "root" ]
then
        file_to_list=""
fi

# Serve fresh cached listing immediately if available
cache_script="${BUILD_HOME}/services/datastore/operations/DatastoreCache.sh"
cache_key="${file_to_list:-root}"

if [ -x "${cache_script}" ]
then
        if "${cache_script}" list "${bucket_type}" "${cache_key}" "${additional_specifier}"
        then
                exit 0
        fi
fi

# Retrieve required deployment context variables
WEBSITE_URL="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" WEBSITE_URL)"
DNS_CHOICE="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" DNS_CHOICE)"
SSL_GENERATION_SERVICE="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" SSL_GENERATION_SERVICE)"

if [ -z "${WEBSITE_URL}" ]
then
        status "Error: Failed to fetch required context variable WEBSITE_URL."
        exit 1
fi

resolver_script="${BUILD_HOME}/services/datastore/operations/ResolveBucketName.sh"
if [ ! -f "${resolver_script}" ] || [ ! -x "${resolver_script}" ]
then
        status "Error: Bucket resolver script missing or not executable at ${resolver_script}"
        exit 1
fi

active_bucket="$("${resolver_script}" "${bucket_type}" "${additional_specifier}")"

# Resolve the active datastore tool from software.dat and validate its object listing driver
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

list_object_driver="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformListFromDatastore.sh"
if [ ! -f "${list_object_driver}" ] || [ ! -x "${list_object_driver}" ]
then
        status "Error: Datastore object listing driver missing or not executable at ${list_object_driver}"
        exit 1
fi

target_object="${active_bucket}/${file_to_list}"
work_area="${BUILD_HOME}/runtime/datastore_workarea"
[ -d "${work_area}" ] || /bin/mkdir -p "${work_area}"
tmp_list="${work_area}/.list_tmp.$$"
trap '/bin/rm -f "${tmp_list}"' EXIT INT TERM

status "Listing datastore path '${target_object}'..." "no"
set +e
"${list_object_driver}" "${target_object}" > "${tmp_list}"
driver_rc=$?
set -e

if [ "${driver_rc}" -ne 0 ]
then
        # Stale-if-error fallback: serve expired cached listing if S3 is temporarily unreachable
        if [ -x "${cache_script}" ] && "${cache_script}" stale-list "${bucket_type}" "${cache_key}" "${additional_specifier}"
        then
                exit 0
        fi
        exit "${driver_rc}"
fi

/bin/cat "${tmp_list}"

# Cache only non-empty listings so build polling loops keep checking live until markers appear
if [ -x "${cache_script}" ] && [ -s "${tmp_list}" ]
then
        "${cache_script}" set-list "${bucket_type}" "${cache_key}" "${tmp_list}" "${additional_specifier}" || true
fi

status "Success! Completed datastore path listing for '${target_object}'." "no"
exit 0


