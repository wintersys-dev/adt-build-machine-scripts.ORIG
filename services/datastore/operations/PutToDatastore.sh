#!/bin/sh
#: Name:        PutToDatastore.sh
#: Purpose:     Resolves target S3 bucket naming topologies by classification and uploads a local file or directory locally or across distributed nodes.
#: Author:      Peter Winter
#: Date:        01/12/2026
#: Version:     1.0
#:
#: Usage:       PutToDatastore.sh <bucket_type> <file_to_put> <place_to_put> <mode> <delete> [additional_specifier]
#:              PutToDatastore.sh [-h|--help]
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
        "${BUILD_HOME}/helpers/services/LogStatusMessages.sh" "${1}" "${2}" 2>/dev/null
}

# Validate mandatory positional parameters
if [ -z "${1}" ] || [ -z "${2}" ] || [ -z "${3}" ] || [ -z "${4}" ] || [ -z "${5}" ]
then
        status "Error: 5 required arguments (<bucket_type> <file_to_put> <place_to_put> <mode> <delete>) and 1 optional argument ([additional_specifier]) expected."
        exit 1
fi

bucket_type="${1}"
file_to_put="${2}"
place_to_put="${3}"
mode="${4}"
delete="${5}"
additional_specifier="${6}"

# Validate topology mode argument
if [ "${mode}" != "local" ] && [ "${mode}" != "distributed" ]
then
        status "Error: Invalid topology mode '${mode}'. Must be 'local' or 'distributed'."
        exit 1
fi

work_area="${BUILD_HOME}/runtime/datastore_workarea"
if [ ! -d "${work_area}" ]
then
        /bin/mkdir -p "${work_area}"
fi

if [ ! -f "${file_to_put}" ]
then
        /bin/touch "${work_area}/${file_to_put}"
        file_to_put_with_path="${work_area}/${file_to_put}"
else
        file_to_put_with_path="${file_to_put}"
fi

# Validate that the local source path exists before proceeding
if [ ! -e "${file_to_put_with_path}" ]
then
        status "Error: Local source file or directory does not exist at '${file_to_put_with_path}'."
        exit 1
fi

# Reset target subpath to empty when "root" is requested
if [ "${place_to_put}" = "root" ]
then
        place_to_put=""
fi

# Retrieve required deployment context variables
S3_ACCESS_KEY="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" S3_ACCESS_KEY)"
WEBSITE_URL="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" WEBSITE_URL)"
DNS_CHOICE="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" DNS_CHOICE)"
SSL_GENERATION_SERVICE="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" SSL_GENERATION_SERVICE)"
SERVER_USER="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" SERVER_USER)"

if [ -z "${S3_ACCESS_KEY}" ] || [ -z "${WEBSITE_URL}" ]
then
        status "Error: Failed to fetch required context variables (S3_ACCESS_KEY or WEBSITE_URL)."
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

# Resolve the active datastore tool from software.dat and validate its upload driver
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

put_object_driver="${BUILD_HOME}/services/datastore/operations/${datastore_tool}/PerformPutToDatastore.sh"
if [ ! -f "${put_object_driver}" ] || [ ! -x "${put_object_driver}" ]
then
        status "Error: Datastore upload driver missing or not executable at ${put_object_driver}"
        exit 1
fi

# Update local cache before upload driver potentially removes source file
cache_script="${BUILD_HOME}/services/datastore/operations/DatastoreCache.sh"
if [ -x "${cache_script}" ] && [ -f "${file_to_put_with_path}" ]
then
        clean_place="${place_to_put%/}"
        obj_name="$(/usr/bin/basename "${file_to_put_with_path}")"
        if [ -n "${clean_place}" ]
        then
                target_key="${clean_place}/${obj_name}"
        else
                target_key="${obj_name}"
        fi
        "${cache_script}" set "${bucket_type}" "${target_key}" "${file_to_put_with_path}" "${additional_specifier}" || true
fi

# Count the number of pipe-delimited S3 providers configured
pipe_count="$(/bin/echo "${S3_ACCESS_KEY}" | /usr/bin/grep -Fo '|' | /usr/bin/wc -l || true)"
no_tokens=$((pipe_count + 1))
count=1

target_destination="${active_bucket}/${place_to_put}"

# Execute datastore upload locally (node 1) or across all distributed S3 nodes
if [ "${mode}" = "local" ]
then
        status "Uploading '${file_to_put_with_path}' to '${target_destination}' in local mode (node 1)..." "no"
        "${put_object_driver}" "${file_to_put_with_path}" "${target_destination}" "${delete}" "${count}"
elif [ "${mode}" = "distributed" ]
then
        pids=""
        failed="0"
        while [ "${count}" -le "${no_tokens}" ]
        do
                status "Uploading '${file_to_put_with_path}' to '${target_destination}' on node ${count} of ${no_tokens}..." "no"
                "${put_object_driver}" "${file_to_put_with_path}" "${target_destination}" "no" "${count}" &
                pids="${pids} $!"
                count=$((count + 1))
        done
        for pid in ${pids}
        do
                if ! wait "${pid}"
                then
                        failed="1"
                fi
        done
        if [ "${failed}" = "1" ]
        then
                status "Error: One or more distributed upload workers failed for '${target_destination}'."
                exit 1
        fi
        if [ "${delete}" = "yes" ] && [ -f "${file_to_put_with_path}" ]
        then
                /bin/rm -f "${file_to_put_with_path}"
        fi
fi



