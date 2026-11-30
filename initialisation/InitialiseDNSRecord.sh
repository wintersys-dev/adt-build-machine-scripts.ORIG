#!/bin/sh
#: Name:        InitialiseDNSRecord.sh
#: Purpose:     Creates or updates the DNS record for a newly built webserver, supporting round-robin load balancing and multi-region setups.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseDNSRecord.sh <ip> <record> <website_url> [auth]
#:              InitialiseDNSRecord.sh [-h|--help]
#:
#: Parameters:
#:   $1         IP address of the webserver to register in DNS
#:   $2         Record mode ("primary" clears existing DNS records before adding)
#:   $3         Target domain/website URL
#:   $4         [Optional] Authentication server mode flag ("yes" or "no")
#:
#: Environment:
#:   BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:
#: Dependencies:
#:   - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:   - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:   - ${BUILD_HOME}/services/dns/GetAllRecordIDs.sh
#:   - ${BUILD_HOME}/services/dns/DeleteRecord.sh
#:   - ${BUILD_HOME}/services/dns/AddRecord.sh
#:   - External binaries: echo, grep, cut, cat, pwd, sleep
#:
#: Exit Codes:
#:   0          DNS record added cleanly or skipped when behind a load balancer
#:   1          Layout faults, missing parameters, or DNS record creation failure after retries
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

ip="${1}"
record="${2}"
website_url="${3}"
auth="${4}"

if [ -z "${ip}" ] || [ -z "${website_url}" ]
then
        /bin/echo "Usage: AddWebserverToDNS.sh <ip> <record> <website_url> [auth]" >&2
        exit 1
fi

# Extract deployment and DNS configuration variables
multi_region="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" MULTI_REGION)"
primary_region="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" PRIMARY_REGION)"
load_balancer="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" LOAD_BALANCER)"

# Register webserver directly in DNS when no load balancer is used or in auth server mode
if [ "${load_balancer}" = "0" ] || [ "${auth}" = "yes" ]
then
        if [ "${multi_region}" = "0" ] || { [ "${multi_region}" = "1" ] && [ "${primary_region}" = "1" ]; }
        then
                set +e
                recordids="$("${BUILD_HOME}/services/dns/GetAllRecordIDs.sh" "${website_url}" "${auth}")"
                get_ids_status="$?"
                set -e

                if [ "${get_ids_status}" -eq 0 ] && [ "${record}" = "primary" ] && [ -n "${recordids}" ]
                then
                        for recordid in ${recordids}
                        do
                                "${BUILD_HOME}/services/dns/DeleteRecord.sh" "${recordid}" "${website_url}" "${auth}"
                        done
                fi
        fi

        exit_code="1"
        count="0"

        while [ "${exit_code}" -ne 0 ] && [ "${count}" -lt 5 ]
        do
                set +e
                "${BUILD_HOME}/services/dns/AddRecord.sh" "${website_url}" "${ip}" "${auth}"
                exit_code="$?"
                set -e

                if [ "${exit_code}" -ne 0 ]
                then
                        /bin/sleep 5
                        count="$((count + 1))"
                fi
        done

        if [ "${exit_code}" -ne 0 ]
        then
                status "Couldn't add ${website_url} record to the DNS system with ip address ${ip}"
                exit 1
        fi

        status "Successfully added ${website_url} DNS record pointing to ${ip}"
fi

exit 0
