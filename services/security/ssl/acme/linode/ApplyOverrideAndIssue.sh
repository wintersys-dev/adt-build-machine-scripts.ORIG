if [ -f "${acme_home}/dnsapi/dns_linode_v4.sh" ]
then
	/bin/cp "${BUILD_HOME}/services/security/ssl/acme/acme-overrides/linode.sh" "${acme_home}/dnsapi/dns_linode_v4.sh"
fi
issue_with_failover "dns_linode_v4"
