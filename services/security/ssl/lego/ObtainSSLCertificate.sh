#!/bin/sh
#: Name:        ObtainSSLCertificate.sh
#: Purpose:     Issues an SSL/TLS certificate via the lego ACME client using DNS-01 challenges on the build machine.
#: Author:      Peter Winter
#: Date:        26/11/2026
#: Version:     2.0
#:
#: Usage:       ObtainSSLCertificate.sh [website_url] [auth: yes|no] [dest_cert] [dest_key]
#:              ObtainSSLCertificate.sh [-h|--help]
#:
#: Parameters:
#:   $1         [Optional] Target domain name (defaults to WEBSITE_URL from build configuration)
#:   $2         [Optional] Set to "yes" to issue using AUTH_SERVER_URL and AUTH_DNS_* credentials
#:   $3         [Optional] Destination path to copy fullchain certificate (cleans staged cert if set)
#:   $4         [Optional] Destination path to copy private key (cleans staged key if set)
#:
#: Environment:
#:   BUILD_HOME Resolved automatically from /home/buildhome.dat and exported
#:
#: Dependencies:
#:   - /home/buildhome.dat
#:   - ${BUILD_HOME}/helpers/services/GetVariableValue.sh
#:   - ${BUILD_HOME}/helpers/services/LogStatusMessages.sh
#:   - ${BUILD_HOME}/installation/InstallLego.sh
#:   - ${BUILD_HOME}/services/security/ssl/lego/<DNS_CHOICE>/LoadCredentials.sh
#:   - /usr/bin/lego
#:   - External binaries: cat, echo, grep, cut, date, mkdir, mv, cp, rm, find, readlink, touch
#:
#: Exit Codes:
#:   0          SSL/TLS certificate issued cleanly by lego
#:   1          Missing /home/buildhome.dat, missing required variables/helpers, or issuance failure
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

# Resolve the build machine toolkit root directory from /home/buildhome.dat
if [ -r /home/buildhome.dat ]
then
        BUILD_HOME="$(/bin/cat /home/buildhome.dat)"
        export BUILD_HOME
else
        /bin/echo "Application build configuration file missing at /home/buildhome.dat" >&2
        exit 1
fi

if [ -z "${BUILD_HOME}" ] || [ ! -d "${BUILD_HOME}" ]
then
        /bin/echo "Error: Resolved BUILD_HOME directory '${BUILD_HOME}' is invalid." >&2
        exit 1
fi

status()
{
        "${BUILD_HOME}/helpers/services/LogStatusMessages.sh" "${1}"
}

website_url="${1}"
auth="${2}"
dest_cert="${3}"
dest_key="${4}"

var_helper="${BUILD_HOME}/helpers/services/GetVariableValue.sh"

if [ ! -x "${var_helper}" ]
then
        status "Error: GetVariableValue.sh missing or not executable at ${var_helper}"
        exit 1
fi

set +e
BUILDOS="$("${var_helper}" 'BUILDOS')"
DNS_CHOICE="$("${var_helper}" 'DNS_CHOICE')"
SSL_LIVE_CERT="$("${var_helper}" 'SSL_LIVE_CERT')"
DNS_USERNAME="$("${var_helper}" 'DNS_USERNAME')"
DNS_SECURITY_KEY="$("${var_helper}" 'DNS_SECURITY_KEY')"
SSL_GENERATION_METHOD="$("${var_helper}" 'SSL_GENERATION_METHOD')"
SSL_GENERATION_SERVICE="$("${var_helper}" 'SSL_GENERATION_SERVICE')"

if [ -n "${website_url}" ]
then
        WEBSITE_URL="${website_url}"
else
        WEBSITE_URL="$("${var_helper}" 'WEBSITE_URL')"
fi

if [ "${auth}" = "yes" ]
then
        WEBSITE_URL="$("${var_helper}" 'AUTH_SERVER_URL')"
        DNS_USERNAME="$("${var_helper}" 'AUTH_DNS_USERNAME')"
        DNS_SECURITY_KEY="$("${var_helper}" 'AUTH_DNS_SECURITY_KEY')"
        DNS_CHOICE="$("${var_helper}" 'AUTH_DNS_CHOICE')"
fi
set -e

if [ -z "${WEBSITE_URL}" ] || [ -z "${DNS_CHOICE}" ] || [ -z "${BUILDOS}" ]
then
        /bin/echo "Error: Missing required SSL/DNS context variables (WEBSITE_URL, DNS_CHOICE, or BUILDOS)." >&2
        exit 1
fi

export GOROOT=/usr/local/go
export GOPATH="${HOME}"
export PATH="${GOPATH}/bin:${GOROOT}/bin:${PATH}"

if [ ! -x /usr/bin/lego ]
then
        "${BUILD_HOME}/installation/InstallLego.sh" "${BUILDOS}"
fi

if [ ! -x /usr/bin/lego ]
then
        /bin/echo "Error: /usr/bin/lego not found or not executable after installation." >&2
        exit 1
fi

lego_dir="${BUILD_HOME}/.lego"

# Rotate any previous lego working directory before starting fresh
if [ -d "${lego_dir}" ]
then
        timestamp="$(/bin/date +%Y%m%d%H%M%S)"
        /bin/mv "${lego_dir}" "${BUILD_HOME}/.lego-previous-${timestamp}"
fi

/bin/mkdir -p "${lego_dir}/accounts" "${lego_dir}/certificates"

url_server=""

if [ "${SSL_GENERATION_METHOD}" = "AUTOMATIC" ] && [ "${SSL_GENERATION_SERVICE}" = "LETSENCRYPT" ]
then
        if [ "${SSL_LIVE_CERT}" = "0" ]
        then
                url_server="--server=https://acme-staging-v02.api.letsencrypt.org/directory"
        else
                url_server="--server=https://acme-v02.api.letsencrypt.org/directory"
        fi
elif [ "${SSL_GENERATION_METHOD}" = "AUTOMATIC" ] && [ "${SSL_GENERATION_SERVICE}" = "ZEROSSL" ]
then
        url_server="--server=https://acme.zerossl.com/v2/DV90"
fi

cleanup_dns_env()
{
        unset CLOUDFLARE_DNS_API_TOKEN CF_API_EMAIL CF_API_KEY \
                DO_AUTH_TOKEN DO_POLLING_INTERVAL DO_PROPAGATION_TIMEOUT \
                EXOSCALE_API_KEY EXOSCALE_API_SECRET EXOSCALE_POLLING_INTERVAL EXOSCALE_PROPAGATION_TIMEOUT \
                LINODE_TOKEN LINODE_POLLING_INTERVAL LINODE_PROPAGATION_TIMEOUT LINODE_HTTP_TIMEOUT \
                VULTR_API_KEY VULTR_POLLING_INTERVAL VULTR_PROPAGATION_TIMEOUT LEGO_DISABLE_CNAME_SUPPORT
}
trap cleanup_dns_env EXIT INT TERM

status "Generating new SSL certificate for the ${DNS_CHOICE} DNS service"

credentials_script="${BUILD_HOME}/services/security/ssl/lego/${DNS_CHOICE}/LoadCredentials.sh"

if [ ! -f "${credentials_script}" ]
then
        status "Error: DNS credentials script not found at ${credentials_script}"
        exit 1
fi

if [ ! -x "${credentials_script}" ]
then
        status "Error: DNS credentials script at ${credentials_script} is not executable."
        exit 1
fi

set +e
. "${credentials_script}"
exit_code="$?"
set -e

if [ "${exit_code}" -ne 0 ]
then
        status "Error: ${credentials_script} exited with error code ${exit_code}."
        exit 1
fi

issuer_cert="${lego_dir}/certificates/${WEBSITE_URL}.issuer.crt"
lego_cert="${lego_dir}/certificates/${WEBSITE_URL}.crt"
lego_key="${lego_dir}/certificates/${WEBSITE_URL}.key"
issued="no"

if [ ! -f "${issuer_cert}" ] || [ -z "$(/usr/bin/find "${issuer_cert}" -mmin -5 2>/dev/null)" ]
then
        status "Please wait, valid certificate not found, trying to issue SSL certificate for your domain ${WEBSITE_URL}"

        count=1
        while [ "${count}" -le 5 ]
        do
                status "Attempting to generate SSL Certificate, this is attempt ${count} of 5"

                set +e
                /usr/bin/lego run --path "${lego_dir}" \
                        --email "${DNS_USERNAME}" \
                        --domains "${WEBSITE_URL}" \
                        --dns "${DNS_CHOICE}" \
                        ${url_server} \
                        --cert.timeout 120 \
                        --dns.resolvers '1.1.1.1:53,8.8.8.8:53' \
                        --accept-tos
                lego_exit="$?"
                set -e

                if [ -L /usr/bin/lego ] && [ "$(/usr/bin/readlink -f /usr/bin/lego)" = "/snap/bin/lego" ]
                then
                        snap_cert_dir="/var/snap/lego/common/.lego/certificates"
                        if [ -f "${snap_cert_dir}/${WEBSITE_URL}.issuer.crt" ]
                        then
                                /bin/cp "${snap_cert_dir}/${WEBSITE_URL}.issuer.crt" "${issuer_cert}"
                                /bin/cp "${snap_cert_dir}/${WEBSITE_URL}.crt" "${lego_cert}"
                                /bin/cp "${snap_cert_dir}/${WEBSITE_URL}.key" "${lego_key}"
                        fi
                fi

                if [ "${lego_exit}" -eq 0 ] && [ -n "$(/usr/bin/find "${issuer_cert}" -mmin -5 2>/dev/null)" ]
                then
                        issued="yes"
                        break
                fi

                count=$((count + 1))
        done
else
        issued="yes"
fi

cleanup_dns_env
trap - EXIT INT TERM

if [ "${issued}" = "yes" ] && [ -f "${lego_cert}" ] && [ -f "${lego_key}" ]
then
        if [ -n "${dest_cert}" ] && [ -n "${dest_key}" ]
        then
                /bin/cp "${lego_cert}" "${dest_cert}"
                /bin/cp "${lego_key}" "${dest_key}"
                /bin/rm -f "${lego_cert}" "${lego_key}"
        fi
        exit 0
fi

[ -n "${dest_cert}" ] && /bin/rm -f "${lego_cert}" "${lego_key}"
status "FAILED TO ISSUE SSL CERTIFICATE (what is SSL_LIVE_CERT set to and have you hit an issuance limit for ${WEBSITE_URL}?)"
status "Will have to exit, can't continue without the SSL certificate being set up"
/usr/bin/touch /tmp/END_IT_ALL
exit 1
