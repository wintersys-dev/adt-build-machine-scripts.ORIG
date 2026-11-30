#!/bin/sh
#: Name:        InitialiseCloudhostConfig.sh
#: Purpose:     Initialises and validates CLI configuration files for the active cloudhost provider (doctl, exo, linode-cli, or vultr-cli).
#: Author:      Peter Winter
#: Date:        30/11/2026
#: Version:     1.0
#:
#: Usage:       InitialiseCloudhostConfig.sh [-h|--help]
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
#:   - ${BUILD_HOME}/initialisation/<cloudhost>/configfiles/*.tmpl
#:   - ${BUILD_HOME}/configuration/software.dat
#:   - Provider CLIs: doctl, exo, linode-cli, vultr
#:   - External binaries: echo, grep, cut, cat, pwd, mkdir, cp, sed, chown, chmod, touch, awk, sleep
#:
#: Exit Codes:
#:   0          Cloudhost CLI configuration initialised and verified cleanly
#:   1          Layout faults, missing credentials/templates, or CLI verification failure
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

abort_build () {
        status "${1}"
        /bin/touch /tmp/END_IT_ALL
        exit 1
}

# Extract cloudhost provider and authentication variables
cloudhost="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" CLOUDHOST)"
token="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" TOKEN)"
cloudhost_account_id="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" CLOUDHOST_ACCOUNT_ID)"
build_identifier="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" BUILD_IDENTIFIER)"
region="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" REGION)"
access_key="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" ACCESS_KEY)"
secret_key="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" SECRET_KEY)"
dns_security_key="$("${BUILD_HOME}/helpers/services/GetVariableValue.sh" DNS_SECURITY_KEY)"

runtime_dir="${BUILD_HOME}/runtime/${cloudhost}/${build_identifier}"
if [ ! -d "${runtime_dir}" ]
then
        /bin/mkdir -p "${runtime_dir}"
fi

# Configure DigitalOcean CLI (doctl)
if [ "${cloudhost}" = "digitalocean" ]
then
        status "Configuring Digital Ocean CLI tool"

        if [ -z "${token}" ]
        then
                abort_build "Couldn't find your digital ocean account personal access token in your template, will have to exit"
        fi

        tmpl_file="${BUILD_HOME}/initialisation/digitalocean/configfiles/digitalocean.tmpl"
        if [ ! -f "${tmpl_file}" ]
        then
                abort_build "Digital Ocean CLI template missing at ${tmpl_file}"
        fi

        /bin/mkdir -p "${BUILD_HOME}/.config/doctl" /root/.config/doctl
        /bin/cp "${tmpl_file}" "${BUILD_HOME}/.config/doctl/config.yaml"
        /bin/sed -i "s|XXXXTOKENXXXX|${token}|g" "${BUILD_HOME}/.config/doctl/config.yaml"

        /bin/echo "${token}" > "${runtime_dir}/TOKEN"
        /bin/chmod 700 "${runtime_dir}/TOKEN"

        /bin/cp "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/config.yaml
        /bin/chown root:root "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/config.yaml
        /bin/chmod 400 "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/config.yaml

        /bin/cp "${BUILD_HOME}/.config/doctl/config.yaml" "${BUILD_HOME}/.config/doctl/dns-do-config.yaml"
        /bin/cp "${BUILD_HOME}/.config/doctl/config.yaml" /root/.config/doctl/dns-do-config.yaml
        /bin/chown root:root "${BUILD_HOME}/.config/doctl/dns-do-config.yaml" /root/.config/doctl/dns-do-config.yaml
        /bin/chmod 400 "${BUILD_HOME}/.config/doctl/dns-do-config.yaml" /root/.config/doctl/dns-do-config.yaml

        /bin/sed -i "s|^access-token.*|access-token: ${dns_security_key}|" "${BUILD_HOME}/.config/doctl/dns-do-config.yaml"
        /bin/sed -i "s|^access-token.*|access-token: ${dns_security_key}|" /root/.config/doctl/dns-do-config.yaml

        set +e
        /usr/local/bin/doctl balance get
        cli_status="$?"
        set -e

        if [ "${cli_status}" -ne 0 ]
        then
                abort_build "Couldn't get the Digitalocean CLI tool to work. Is your personal access token valid in your template?"
        fi
fi

# Configure Exoscale CLI (exo)
if [ "${cloudhost}" = "exoscale" ]
then
        status "Configuring Exoscale CLI tool"

        if [ -z "${cloudhost_account_id}" ]
        then
                abort_build "Couldn't find your exoscale cloud email address in your template, will have to exit"
        fi

        if [ -z "${region}" ]
        then
                abort_build "Couldn't find your region in your template, will have to exit"
        fi

        if [ -z "${access_key}" ]
        then
                abort_build "Couldn't find your access key in your template, will have to exit"
        fi

        if [ -z "${secret_key}" ]
        then
                abort_build "Couldn't find your secret key in your template, will have to exit"
        fi

        tmpl_file="${BUILD_HOME}/initialisation/exoscale/configfiles/exoscale.tmpl"
        if [ ! -f "${tmpl_file}" ]
        then
                abort_build "Exoscale CLI template missing at ${tmpl_file}"
        fi

        /bin/cp "${tmpl_file}" "${BUILD_HOME}/.exoscale.toml"
        /bin/sed -i "s|XXXXCLOUDEMAILADDRESSXXXX|${cloudhost_account_id}|g" "${BUILD_HOME}/.exoscale.toml"
        /bin/sed -i "s|XXXXREGIONXXXX|${region}|g" "${BUILD_HOME}/.exoscale.toml"
        /bin/sed -i "s|XXXXACCESSKEYXXXX|${access_key}|g" "${BUILD_HOME}/.exoscale.toml"
        /bin/sed -i "s|XXXXSECRETKEYXXXX|${secret_key}|g" "${BUILD_HOME}/.exoscale.toml"

        /bin/mkdir -p /root/.config/exoscale
        /bin/cp "${BUILD_HOME}/.exoscale.toml" /root/.config/exoscale/exoscale.toml
        /bin/chown root:root "${BUILD_HOME}/.exoscale.toml" /root/.config/exoscale/exoscale.toml
        /bin/chmod 400 "${BUILD_HOME}/.exoscale.toml" /root/.config/exoscale/exoscale.toml

        /bin/cp "${BUILD_HOME}/.exoscale.toml" "${BUILD_HOME}/.dns-exoscale.toml"
        /bin/cp /root/.config/exoscale/exoscale.toml /root/.config/exoscale/dns-exoscale.toml

        dns_access_key="$(/bin/echo "${dns_security_key}" | /usr/bin/awk -F':' '{print $1}')"
        dns_secret_key="$(/bin/echo "${dns_security_key}" | /usr/bin/awk -F':' '{print $2}')"

        /bin/sed -i "s|key.*|key = \"${dns_access_key}\"|" "${BUILD_HOME}/.dns-exoscale.toml"
        /bin/sed -i "s|secret.*|secret = \"${dns_secret_key}\"|" "${BUILD_HOME}/.dns-exoscale.toml"
        /bin/sed -i "s|key.*|key = \"${dns_access_key}\"|" /root/.config/exoscale/dns-exoscale.toml
        /bin/sed -i "s|secret.*|secret = \"${dns_secret_key}\"|" /root/.config/exoscale/dns-exoscale.toml

        set +e
        /usr/bin/exo status
        cli_status="$?"
        set -e

        if [ "${cli_status}" -ne 0 ]
        then
                abort_build "Couldn't get the Exoscale CLI tool to work. Are your API access keys valid in your template?"
        fi
fi

# Configure Linode CLI (linode-cli)
orchestration_tool="$(/usr/bin/awk -F':' '/^ORCHESTRATION_TOOL:/ {print $NF}' "${BUILD_HOME}/configuration/software.dat")"
if [ "${cloudhost}" = "linode-DISABLED" ] && [ "${orchestration_tool}" = "cli" ]
then
        status "Configuring Linode CLI tool"

        if [ -z "${cloudhost_account_id}" ]
        then
                abort_build "Couldn't find your linode account username in your template, will have to exit"
        fi

        if [ -z "${token}" ]
        then
                abort_build "Couldn't find your linode account personal access token in your template, will have to exit"
        fi

        if [ -z "${region}" ]
        then
                abort_build "Couldn't find your region id in your template, will have to exit"
        fi

        tmpl_file="${BUILD_HOME}/initialisation/linode/configfiles/linode-cli.tmpl"
        if [ ! -f "${tmpl_file}" ]
        then
                abort_build "Linode CLI template missing at ${tmpl_file}"
        fi

        /bin/cp "${tmpl_file}" "${BUILD_HOME}/.linode-cli"
        /bin/sed -i "s|XXXXLINODEACCOUNTUSERNAMEXXXX|${cloudhost_account_id}|g" "${BUILD_HOME}/.linode-cli"
        /bin/sed -i "s|XXXXTOKENXXXX|${token}|g" "${BUILD_HOME}/.linode-cli"
        /bin/sed -i "s|XXXXREGIONXXXX|${region}|g" "${BUILD_HOME}/.linode-cli"

        /bin/mkdir -p /root/.config
        /bin/echo "${token}" > "${runtime_dir}/TOKEN"
        /bin/chmod 700 "${runtime_dir}/TOKEN"

        /bin/cp "${BUILD_HOME}/.linode-cli" /root/.config/linode-cli
        /bin/chown root:root /root/.config/linode-cli "${BUILD_HOME}/.linode-cli"
        /bin/chmod 400 /root/.config/linode-cli "${BUILD_HOME}/.linode-cli"

        /bin/cp "${BUILD_HOME}/.linode-cli" "${BUILD_HOME}/.dns-linode-cli"
        /bin/cp /root/.config/linode-cli /root/.config/dns-linode-cli

        /bin/sed -i "s|^token.*|token = ${dns_security_key}|" "${BUILD_HOME}/.dns-linode-cli"
        /bin/sed -i "s|^token.*|token = ${dns_security_key}|" /root/.config/dns-linode-cli

        if /bin/grep -q '^CLOUDCLITOOL:linode-cli:snap' "${BUILD_HOME}/configuration/software.dat"
        then
                /snap/bin/linode-cli >/dev/null 2>&1 &
                count="0"
                while { [ ! -f /root/snap/linode-cli/current/.config/linode-cli ] || [ ! -f /root/snap/linode-cli/current/.config/dns-linode-cli ]; } && [ "${count}" -lt 5 ]
                do
                        /bin/cp /root/.config/linode-cli /root/snap/linode-cli/current/.config/linode-cli >/dev/null 2>&1 || true
                        /bin/cp /root/.config/dns-linode-cli /root/snap/linode-cli/current/.config/dns-linode-cli >/dev/null 2>&1 || true
                        count="$((count + 1))"
                        /bin/sleep 5
                done
        fi

        set +e
        /usr/local/bin/linode-cli account view
        cli_status="$?"
        set -e

        if [ "${cli_status}" -ne 0 ]
        then
                abort_build "Couldn't get the Linode CLI tool to work. Is your personal access token valid in your template?"
        fi

        /usr/local/bin/linode-cli region-table >/dev/null

        /bin/sed -i "s|${token}|\$TOKEN|g" "${BUILD_HOME}/.linode-cli"
        /bin/sed -i "s|${token}|\$TOKEN|g" /root/.config/linode-cli
        /bin/sed -i "s|${token}|\$TOKEN|g" "${BUILD_HOME}/.dns-linode-cli"
        /bin/sed -i "s|${token}|\$TOKEN|g" /root/.config/dns-linode-cli
fi

# Configure Vultr CLI (vultr-cli)
if [ "${cloudhost}" = "vultr" ]
then
        status "Configuring Vultr CLI tool"

        if [ -z "${token}" ]
        then
                abort_build "Couldn't find your vultr API key from your template - will have to exit...."
        fi

        /bin/echo "${token}" > "${runtime_dir}/TOKEN"
        /bin/echo "api-key: ${token}" > "${BUILD_HOME}/.vultr-cli.yaml"
        /bin/echo "api-key: ${token}" > /root/.vultr-cli.yaml
        /bin/chown root:root "${runtime_dir}/TOKEN" "${BUILD_HOME}/.vultr-cli.yaml" /root/.vultr-cli.yaml
        /bin/chmod 400 "${runtime_dir}/TOKEN" "${BUILD_HOME}/.vultr-cli.yaml" /root/.vultr-cli.yaml

        /bin/echo "${dns_security_key}" > "${runtime_dir}/DNS_TOKEN"
        /bin/echo "api-key: ${dns_security_key}" > "${BUILD_HOME}/.dns-vultr-cli.yaml"
        /bin/echo "api-key: ${dns_security_key}" > /root/.dns-vultr-cli.yaml
        /bin/chown root:root "${runtime_dir}/DNS_TOKEN" "${BUILD_HOME}/.dns-vultr-cli.yaml" /root/.dns-vultr-cli.yaml
        /bin/chmod 400 "${runtime_dir}/DNS_TOKEN" "${BUILD_HOME}/.dns-vultr-cli.yaml" /root/.dns-vultr-cli.yaml

        set +e
        /usr/bin/vultr account info
        cli_status="$?"
        set -e

        if [ "${cli_status}" -ne 0 ]
        then
                abort_build "Couldn't get the Vultr CLI tool to work. Is your personal access token valid in your template?"
        fi
fi

/bin/echo "${cloudhost}" > "${BUILD_HOME}/runtime/BUILD_MACHINE_CLOUDHOST"

exit 0

