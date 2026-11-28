export EXOSCALE_API_KEY="$(printf '%s\n' "${DNS_SECURITY_KEY}" | /usr/bin/awk -F':' '{print $1}')"
export EXOSCALE_API_SECRET="$(printf '%s\n' "${DNS_SECURITY_KEY}" | /usr/bin/awk -F':' '{print $2}')"
export EXOSCALE_POLLING_INTERVAL=30
export EXOSCALE_PROPAGATION_TIMEOUT=600
