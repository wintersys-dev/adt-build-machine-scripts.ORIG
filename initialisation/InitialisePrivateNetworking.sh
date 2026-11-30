#!/bin/sh
#: Name:        InitialisePrivateNetworking.sh
#: Purpose:     Configures the secondary private network interface (eth1) via Netplan on the build machine when required by the cloudhost.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialisePrivateNetworking.sh [cloudhost]
#:              InitialisePrivateNetworking.sh [-h|--help]
#:
#: Parameters:
#:   $1         [Optional] Target cloudhost identifier (defaults to CLOUDHOST from GetVariableValue.sh)
#:
#: Environment:
#:   BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:
#: Dependencies:
#:   - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:   - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:   - ${BUILD_HOME}/initialisation/privatenetworking/exoscale/eth1.yaml
#:   - External binaries: echo, grep, cut, cat, pwd, cp, chmod, netplan
#:
#: Exit Codes:
#:   0          Private networking configured cleanly or skipped when not required
#:   1          Layout faults, missing Netplan template, or netplan apply failure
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

if [ -n "${1}" ]
then
        cloudhost="${1}"
else
        cloudhost="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" CLOUDHOST)"
fi

if [ "${cloudhost}" = "exoscale" ]
then
        netplan_src="${BUILD_HOME}/initialisation/privatenetworking/exoscale/eth1.yaml"
        netplan_dst="/etc/netplan/eth1.yaml"

        if [ ! -f "${netplan_src}" ]
        then
                /bin/echo "Netplan configuration template missing at ${netplan_src}" >&2
                exit 1
        fi

        status "Configuring eth1 private network interface via Netplan for ${cloudhost}"
        /bin/cp "${netplan_src}" "${netplan_dst}"
        /bin/chmod 600 "${netplan_dst}"
        /usr/sbin/netplan apply
fi

exit 0
