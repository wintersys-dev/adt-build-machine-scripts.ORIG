if [ -f "${acme_home}/dnsapi/dns_exoscale.sh" ]
then
	/bin/cp "${BUILD_HOME}/services/security/ssl/acme/acme-overrides/exoscale.sh" "${acme_home}/dnsapi/dns_exoscale.sh"
fi
issue_with_failover "dns_exoscale"
