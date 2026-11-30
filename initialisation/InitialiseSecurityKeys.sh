#!/bin/sh
#: Name:        InitialiseSecurityKeys.sh
#: Purpose:     Removes stale SSH build keys and generates fresh cryptographic key pairs (rsa, ecdsa, or ed25519) for infrastructure provisioning.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseSecurityKeys.sh [-h|--help]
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
#:   - External binaries: echo, grep, cut, cat, pwd, mkdir, rm, ssh-keygen, chmod
#:
#: Exit Codes:
#:   0          Security keys generated and permissions applied cleanly
#:   1          Layout faults, missing configuration variables, unsupported algorithm, or keygen failure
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

# Extract cloudhost, build identifier, and SSH key algorithm settings
cloudhost="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" CLOUDHOST)"
build_identifier="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" BUILD_IDENTIFIER)"
algorithm="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" ALGORITHM)"

if [ -z "${cloudhost}" ] || [ -z "${build_identifier}" ] || [ -z "${algorithm}" ]
then
        /bin/echo "Missing required configuration (CLOUDHOST, BUILD_IDENTIFIER, or ALGORITHM)" >&2
        exit 1
fi

keys_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}/keys"
build_key="${keys_dir}/id_${algorithm}_AGILE_DEPLOYMENT_BUILD_KEY_${build_identifier}"

if [ ! -d "${keys_dir}" ]
then
        /bin/mkdir -p "${keys_dir}"
else
        /bin/rm -f "${keys_dir:?}"/*
fi

status "Generating ${algorithm} SSH security key pair for build ${build_identifier}"

case "${algorithm}" in
        rsa)
                /usr/bin/ssh-keygen -t rsa -b 4096 -N "" -f "${build_key}"
                ;;
        ecdsa)
                /usr/bin/ssh-keygen -t ecdsa -b 521 -N "" -f "${build_key}"
                ;;
        ed25519)
                /usr/bin/ssh-keygen -t ed25519 -N "" -f "${build_key}"
                ;;
        *)
                /bin/echo "Unsupported SSH key algorithm: ${algorithm}" >&2
                exit 1
                ;;
esac

/bin/chmod 600 "${build_key}"
/bin/chmod 644 "${build_key}.pub"

exit 0
