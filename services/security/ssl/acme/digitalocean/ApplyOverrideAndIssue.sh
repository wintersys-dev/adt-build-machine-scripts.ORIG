if [ -f "${acme_home}/dnsapi/dns_dgon.sh" ]
then
	/bin/cp "${BUILD_HOME}/services/security/ssl/acme/acme-overrides/digitalocean.sh" "${acme_home}/dnsapi/dns_dgon.sh"
fi
issue_with_failover "dns_dgon"
