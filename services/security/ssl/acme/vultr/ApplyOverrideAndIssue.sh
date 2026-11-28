if [ -f "${acme_home}/dnsapi/dns_vultr.sh" ]
then
	/bin/cp "${BUILD_HOME}/services/security/ssl/acme/acme-overrides/vultr.sh" "${acme_home}/dnsapi/dns_vultr.sh"
fi
issue_with_failover "dns_vultr"
