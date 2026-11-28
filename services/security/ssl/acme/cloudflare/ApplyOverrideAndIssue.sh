zone_name="$(printf '%s\n' "${WEBSITE_URL}" | /usr/bin/cut -d'.' -f2-)"
set +e
zone_id="$("${BUILD_HOME}/services/dns/GetZoneID.sh" "${zone_name}")"
set -e

if [ -z "${zone_id}" ]
then
  "${BUILD_HOME}/services/dns/CreateZone.sh" "${WEBSITE_URL}"
fi

case "${DNS_SECURITY_KEY}" in
	*:::*)
		account_id="$(printf '%s\n' "${DNS_SECURITY_KEY}" | /usr/bin/awk -F':::' '{print $1}')"
		api_token="$(printf '%s\n' "${DNS_SECURITY_KEY}" | /usr/bin/awk -F':::' '{print $2}')"
		export CF_Account_ID="${account_id}"
		export CF_Token="${api_token}"
		;;
    *)
		export CF_Key="${DNS_SECURITY_KEY}"
		export CF_Email="${DNS_USERNAME}"
		;;
esac

issue_with_failover "dns_cf"
