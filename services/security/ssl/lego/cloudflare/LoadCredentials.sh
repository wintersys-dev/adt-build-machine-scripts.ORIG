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
          cloudflare_dns_api_token="$(printf '%s\n' "${DNS_SECURITY_KEY}" | /usr/bin/awk -F':::' '{print $2}')"
          export CLOUDFLARE_DNS_API_TOKEN="${cloudflare_dns_api_token}"
          ;;
      *)
          export CF_API_EMAIL="${DNS_USERNAME}"
          export CF_API_KEY="${DNS_SECURITY_KEY}"
          ;;
esac
