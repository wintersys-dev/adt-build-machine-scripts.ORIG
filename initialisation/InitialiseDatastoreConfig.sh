#!/bin/sh
#: Name:        InitialiseDatastoreConfig.sh
#: Purpose:     Initialises S3 datastore client configuration files (s3cmd, s5cmd, rclone), verifies connectivity, and cleans stale buckets.
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseDatastoreConfig.sh [count]
#:              InitialiseDatastoreConfig.sh <s3_access_key> [s3_secret_key] [s3_location] [s3_host_base] [count]
#:              InitialiseDatastore.sh [-h|--help]
#:
#: Parameters:
#:   $1         [Optional] Instance index integer (count) OR S3 access key override
#:   $2         [Optional] S3 secret key override
#:   $3         [Optional] S3 region/location override
#:   $4         [Optional] S3 endpoint host base override
#:   $5         [Optional] Instance index integer (count) when credentials are passed positionally
#:
#: Environment:
#:   BUILD_HOME Root directory of the ADT build-machine scripts (resolved via /home/buildhome.dat)
#:
#: Dependencies:
#:   - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:   - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:   - ${BUILD_HOME}/configuration/software.dat
#:   - ${BUILD_HOME}/initialisation/datastore/configfiles/s3-cfg.tmpl
#:   - ${BUILD_HOME}/initialisation/datastore/configfiles/rclone-cfg.tmpl
#:   - ${BUILD_HOME}/services/datastore/operations/MountDatastore.sh
#:   - ${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh
#:   - ${BUILD_HOME}/services/datastore/operations/ListDatastore.sh
#:   - ${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh
#:   - External binaries: echo, grep, cut, cat, pwd, rm, cp, sed, mkdir, touch, awk
#:
#: Exit Codes:
#:   0          Datastore client configured, verified, and initialised cleanly
#:   1          Layout faults, missing credentials/templates, user abort, or datastore connectivity failure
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


# Extract datastore and deployment configuration variables
s3_access_key="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" S3_ACCESS_KEY)"
s3_secret_key="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" S3_SECRET_KEY)"
s3_location="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" S3_LOCATION)"
s3_host_base="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" S3_HOST_BASE)"
website_url="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" WEBSITE_URL)"
multi_region="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" MULTI_REGION)"
no_authenticators="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" NO_AUTHENTICATORS)"
primary_region="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" PRIMARY_REGION)"
count="1"

# Parse optional positional overrides
if [ -n "${1}" ]
then
        case "${1}" in
                *[!0-9]*)
                        s3_access_key="${1}"
                        ;;
                *)
                        count="${1}"
                        ;;
        esac
fi

if [ -n "${2}" ]
then
        s3_secret_key="${2}"
fi

if [ -n "${3}" ]
then
        s3_location="${3}"
fi

if [ -n "${4}" ]
then
        s3_host_base="${4}"
fi

if [ -n "${5}" ]
then
        count="${5}"
fi

status ""
status "##############################"
status "Configuring datastore tools..."
status "##############################"
software_dat="${BUILD_HOME}/configuration/software.dat"

# Configure s3cmd when enabled
if /bin/grep -q '^DATASTORETOOL:.*s3cmd' "${software_dat}"
then
        if [ -z "${s3_access_key}" ]
        then
                status "Couldn't find the access key for your datastore, can't go on without it, will have to exit" >&2
                exit 1
        fi

        if [ -z "${s3_secret_key}" ]
        then
                status "Couldn't find the secret key for your datastore, can't go on without it, will have to exit"  >&2
                exit 1
        fi

        if [ -z "${s3_location}" ]
        then
                status "Couldn't find the location parameter for your datastore, can't go on without it, will have to exit"  >&2
                exit 1
        fi

        if [ -z "${s3_host_base}" ]
        then
                status "Couldn't find the hostbase parameter for your datastore, can't go on without it, will have to exit"  >&2
                exit 1
        fi

        tmpl_file="${BUILD_HOME}/initialisation/datastore/configfiles/s3-cfg.tmpl"
        if [ ! -f "${tmpl_file}" ]
        then
                status "Datastore template missing at ${tmpl_file}"  >&2
                exit 1
        fi

        /bin/rm -f "${BUILD_HOME}/.s3cfg-${count}" "/root/.s3cfg-${count}"
        /bin/cp "${tmpl_file}" "${BUILD_HOME}/.s3cfg-${count}"

        /bin/sed -i "s|XXXXACCESSKEYXXXX|${s3_access_key}|g" "${BUILD_HOME}/.s3cfg-${count}"
        /bin/sed -i "s|XXXXSECRETKEYXXXX|${s3_secret_key}|g" "${BUILD_HOME}/.s3cfg-${count}"
        /bin/sed -i "s|XXXXLOCATIONXXXX|${s3_location}|g" "${BUILD_HOME}/.s3cfg-${count}"
        /bin/sed -i "s|XXXXHOSTBASEXXXX|${s3_host_base}|g" "${BUILD_HOME}/.s3cfg-${count}"

        if ! /bin/grep -q '^alias s3cmd=' /root/.bashrc
        then
                /bin/echo "alias s3cmd='/usr/bin/s3cmd --config=/root/.s3cfg-1 --host=https://${s3_host_base} '" >> /root/.bashrc
        fi

        /bin/cp "${BUILD_HOME}/.s3cfg-${count}" "/root/.s3cfg-${count}"
fi

# Configure s5cmd when enabled
if /bin/grep -q '^DATASTORETOOL:.*s5cmd' "${software_dat}"
then
        if [ -z "${s3_access_key}" ]
        then
                status "Couldn't find the access key for your datastore, can't go on without it, will have to exit"  >&2
                exit 1
        fi

        if [ -z "${s3_secret_key}" ]
        then
                status "Couldn't find the secret key for your datastore, can't go on without it, will have to exit"  >&2
                exit 1
        fi

        if [ -z "${s3_host_base}" ]
        then
                status "Couldn't find the hostbase parameter for your datastore, can't go on without it, will have to exit"  >&2
                exit 1
        fi

        /bin/rm -f "${BUILD_HOME}/.s5cfg-${count}" "/root/.s5cfg-${count}"

        {
                /bin/echo "[default]"
                /bin/echo "aws_access_key_id = ${s3_access_key}"
                /bin/echo "aws_secret_access_key = ${s3_secret_key}"
                /bin/echo "host_base = ${s3_host_base}"
        } > "${BUILD_HOME}/.s5cfg-${count}"

        if ! /bin/grep -q '^alias s5cmd=' /root/.bashrc
        then
                s5_endpoint="$(/bin/echo "${s3_host_base}" | /usr/bin/awk -F'|' '{print $1}')"
                /bin/echo "alias s5cmd='/usr/bin/s5cmd --credentials-file /root/.s5cfg-1 --endpoint-url https://${s5_endpoint} '" >> /root/.bashrc
        fi

        /bin/cp "${BUILD_HOME}/.s5cfg-${count}" "/root/.s5cfg-${count}"
fi

# Configure rclone when enabled
if /bin/grep -q '^DATASTORETOOL:.*rclone' "${software_dat}"
then
        if [ -z "${s3_access_key}" ]
        then
                status  "Couldn't find the S3_ACCESS_KEY setting"
                exit 1
        fi

        if [ -z "${s3_secret_key}" ]
        then
                status "Couldn't find the S3_SECRET_KEY setting"
                exit 1
        fi

        if [ -z "${s3_location}" ]
        then
                status "Couldn't find the S3_LOCATION setting"
                exit 1
        fi

        if [ -z "${s3_host_base}" ]
        then
                status "Couldn't find the S3_HOST_BASE setting"
                exit 1
        fi

        tmpl_file="${BUILD_HOME}/initialisation/datastore/configfiles/rclone-cfg.tmpl"
        if [ ! -f "${tmpl_file}" ]
        then
                status "Datastore template missing at ${tmpl_file}"
                exit 1
        fi

        /bin/rm -f "${BUILD_HOME}/.rclone.cfg-${count}"
        /bin/cp "${tmpl_file}" "${BUILD_HOME}/.rclone.cfg-${count}"

        /bin/sed -i "s|XXXXACCESSKEYXXXX|${s3_access_key}|g" "${BUILD_HOME}/.rclone.cfg-${count}"
        /bin/sed -i "s|XXXXSECRETKEYXXXX|${s3_secret_key}|g" "${BUILD_HOME}/.rclone.cfg-${count}"
        /bin/sed -i "s|XXXXLOCATIONXXXX|${s3_location}|g" "${BUILD_HOME}/.rclone.cfg-${count}"
        /bin/sed -i "s|XXXXHOSTBASEXXXX|${s3_host_base}|g" "${BUILD_HOME}/.rclone.cfg-${count}"

        if ! /bin/grep -q '^alias rclone=' /root/.bashrc
        then
                rclone_endpoint="$(/bin/echo "${s3_host_base}" | /usr/bin/awk -F'|' '{print $1}')"
                /bin/echo "alias rclone='/usr/bin/rclone --config /root/.config/rclone/rclone.conf-1 --s3-endpoint https://${rclone_endpoint} '" >> /root/.bashrc
        fi

        /bin/mkdir -p /root/.config/rclone "${BUILD_HOME}/.config/rclone"
        /bin/cp "${BUILD_HOME}/.rclone.cfg-${count}" "/root/.config/rclone/rclone.conf-${count}"
        /bin/cp "${BUILD_HOME}/.rclone.cfg-${count}" "${BUILD_HOME}/.config/rclone/rclone.conf-${count}"
fi
# Verify datastore access using a temporary ad-hoc bucket
set +e
"${BUILD_HOME}/services/datastore/operations/MountDatastore.sh" "ad-hoc" "local" "1$$agile" 3>&1 2>/dev/null
mount_status="$?"
"${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh" "ad-hoc" "local" "1$$agile" 3>&1 2>/dev/null
delete_status="$?"
set -e

if [ "${mount_status}" -ne 0 ] || [ "${delete_status}" -ne 0 ]
then
        status "I can't access your datastore, it isn't possible to continue. Please check the following settings in the template you are using:"
        stauts "S3_ACCESS_KEY,S3_SECRET_KEY,S3_LOCATION and S3_HOST_BASE"
        exit 1
fi

# Handle multi-region primary datastore reset with user confirmation
if [ "${multi_region}" = "1" ] && [ "${primary_region}" = "1" ]
then
        set +e
        "${BUILD_HOME}/services/datastore/operations/ListDatastore.sh" "multi-region"
        mr_list_status="$?"
        set -e

        if [ "${mr_list_status}" -ne 1 ]
        then
                status "####################HALT################################"
                status "You are deploying a primary region, are you sure as I am about to delete existing multi-region"
                status "credentials and any existing primary region configuration are you sure 100%? (Y|y), anything else to exit"
                status "####################HALT###############################"
                read -r response
                if [ "${response}" != "Y" ] && [ "${response}" != "y" ]
                then
                        status "Primary region multi-region reset aborted by user"
                        exit 1
                fi
                "${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh" "multi-region" "delete-all" "distributed"
        else
                "${BUILD_HOME}/services/datastore/operations/MountDatastore.sh" "multi-region" "distributed"
        fi
fi

# Clean stale single-region / primary-region configuration and distributed state buckets
if [ "${multi_region}" = "0" ] || { [ "${multi_region}" = "1" ] && [ "${primary_region}" = "1" ]; }
then
        website_url_token="$(/bin/echo "${website_url}-config" | /bin/sed 's|\.|\\-|g').*"
        set +e
        bucket_list="$("${BUILD_HOME}/services/datastore/operations/ListDatastore.sh" "all" | /bin/grep -oE "${website_url_token}[^[:space:]]+")"
        set -e

        for bucket in ${bucket_list}
        do
                additional_specifier="$(/bin/echo "${bucket}" | /usr/bin/awk -F'-' '{print $NF}')"
                "${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh" "config" "local" "${additional_specifier}"
        done

        for dist_ds in \
                "firewall-auth-laptop-ips" \
                "firewall-emailed-links" \
                "basic-auth-credentials" \
                "whitelist-auth-laptop-ips" \
                "wire-guard" \
                "wire-guard-emails" \
                "wire-guard-emailed-links"
        do
                set +e
                "${BUILD_HOME}/services/datastore/operations/ListDatastore.sh" "${dist_ds}"
                ds_list_status="$?"
                set -e

                if [ "${ds_list_status}" -ne 1 ]
                then
                        "${BUILD_HOME}/services/datastore/operations/DeleteFromDatastore.sh" "${dist_ds}" "root" "distributed"
                fi
        done
fi

# Clean stale authentication server config buckets when authenticators are enabled
if [ -n "${no_authenticators}" ] && [ "${no_authenticators}" != "0" ]
then
        auth_website_url="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" AUTH_SERVER_URL)"
        auth_url_token="$(/bin/echo "${auth_website_url}-config" | /bin/sed 's|\.|\\-|g').*"
        set +e
        auth_bucket_list="$("${BUILD_HOME}/services/datastore/operations/ListDatastore.sh" "all" | /bin/grep -oE "${auth_url_token}[^[:space:]]+")"
        set -e

        for bucket in ${auth_bucket_list}
        do
                additional_specifier="$(/bin/echo "${bucket}" | /usr/bin/awk -F'-' '{print $NF}')"
                "${BUILD_HOME}/services/datastore/operations/DeleteDatastore.sh" "config" "local" "${additional_specifier}"
        done
fi

exit 0
