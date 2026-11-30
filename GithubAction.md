That is the sharpest engineering call you can make.
Publishing it as a documented advisory—rather than baking GitHub Actions workflows or provider-specific wake-up logic into Wintersys ADT—keeps your core toolkit 100% vendor-neutral, zero-dependency, and focused strictly on server orchestration. Users who want to use GitHub Actions, a Raspberry Pi cron job at home, or a Cloudflare Worker to wake their build machine have the exact blueprint, while you avoid inheriting responsibility for managing their CI/CD tokens or cloud API quirks.
Here is a concise, drop-in advisory note you can add straight to your ADT security/operations docs:

Operational Advisory: Keeping Your Build Machine Offline

For optimal security, Wintersys ADT is designed so that your Build Machine only needs to be online during active provisioning or maintenance. Keeping the Build Machine powered off when idle minimizes network exposure and reduces hourly compute costs.
Because automated SSL/TLS renewals (acme.sh) run centrally from the Build Machine rather than on your production webservers, powering off the Build Machine prevents standard local cron jobs from running daily expiry checks.

Recommended Pattern: Scheduled External Wake-Up

If you keep your Build Machine powered off between deployments, you can automate daily SSL checks using an external scheduler (such as GitHub Actions, a home server/Raspberry Pi, or a serverless cron trigger) to briefly power on the instance:
1. External Trigger: A daily scheduled task calls your cloud provider's API to power on the Build Machine.
2. Boot-Time Check: A startup script (@reboot) on the Build Machine runs acme.sh --cron and pushes any renewed certificates to your webservers over SSH.
3. Auto-Shutdown: Once the check completes (and provided no administrator is logged in via SSH), the Build Machine shuts itself down automatically.

Security Guidance for External Triggers

If you choose to use GitHub Actions (or any third-party scheduler) to wake your Build Machine:
• Use a private repository for any operational workflows.
• Scope your API token to least privilege: Create a dedicated token restricted strictly to powering on your Build Machine VM rather than using a full-account read/write API key.
• Avoid third-party workflow actions: Use standard curl on a base runner rather than unverified marketplace actions.
If you'd like to expand your documentation set next, let me know:
• Whether you want a matching advisory for storing user configs and sops secrets in a separate repository
• Any other operational or security topics you want covered for ADT users

