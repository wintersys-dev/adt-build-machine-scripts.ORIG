Below is a clean, Markdown-formatted documentation page you can drop straight into your Wintersys ADT documentation repository.

Automated SSL Renewal with an Offline Build Machine


Overview

For maximum security and minimal running costs, your Wintersys ADT Build Machine should remain powered off whenever you are not actively provisioning infrastructure. Keeping the build machine offline protects your SSH keys, cloud API credentials, and deployment configuration from network exposure.
However, keeping the build machine offline creates a challenge for SSL/TLS certificate renewals: if the build machine is powered off, standard cron jobs cannot run acme.sh to renew expiring Let's Encrypt certificates and push them to your webservers.
To solve this without installing ACME clients or storing DNS API credentials on your production webservers, you can use GitHub Actions as a lightweight external wake-up trigger.

How It Works

Show Code
Download diagram SVG
1. Daily Wake-Up Trigger: A scheduled GitHub Actions workflow runs once per day and sends a single API request to your cloud provider to power on your Build Machine.
2. Unattended Check & Push: Upon booting, the Build Machine runs acme.sh --cron. If any certificates are due for renewal (typically within 30 days of expiry), it renews them via DNS-01 challenge, pushes the updated .crt and .key files to your webservers over SSH, and gracefully reloads the webserver service.
3. Automatic Shutdown: Once the check completes, the Build Machine powers itself off—remaining online for less than two minutes per day.

Prerequisites

• A private GitHub repository (such as your adt-config repository) with GitHub Actions enabled.
• Cloud Provider API Token with permission to power on your Build Machine VM.
• Build Machine Instance ID (the numeric or UUID identifier of your Build Machine VM).
• Centralized acme.sh setup configured on the Build Machine using DNS-01 validation.

Step 1: Configure the Build Machine Boot & Shutdown Script

On your Build Machine, create a POSIX-compliant startup script that checks certificates on boot and powers the machine down afterward.

1. Create /usr/local/bin/adt-ssl-bootcheck.sh

sh
#!/bin/sh
set -eu

# Allow network interfaces and DNS resolvers time to initialize
sleep 15

# Run the ADT certificate renewal and SSH distribution script
# Replace with your sops wrapper if secrets are encrypted at rest:
# sops exec-env /etc/adt/secrets.enc.env '/opt/adt/scripts/renew-ssl.sh'
/opt/adt/scripts/renew-ssl.sh || true

# Safety Check: Do NOT shut down if an administrator is logged in
# or if a manual maintenance lockfile exists.
if [ -f /tmp/adt-keep-alive ] || [ -n "$(who)" ]; then
    exit 0
fi

# Power off the Build Machine cleanly
shutdown -h now
Use code with caution.
Make the script executable:
sh
chmod 700 /usr/local/bin/adt-ssl-bootcheck.sh
Use code with caution.
Note on Manual Maintenance: Whenever you manually boot your Build Machine from your cloud provider's control panel to perform deployments, logging in via SSH automatically prevents the script from shutting the machine down ([ -n "$(who)" ]). For extra safety during unattended work, run touch /tmp/adt-keep-alive.

2. Trigger the Script on Boot

Add an @reboot entry to the root user's crontab (crontab -e):
cron
@reboot /usr/local/bin/adt-ssl-bootcheck.sh >> /var/log/adt-ssl-bootcheck.log 2>&1
Use code with caution.

Step 2: Add Cloud Credentials to GitHub Secrets

In your private GitHub repository, navigate to Settings → Secrets and variables → Actions and add the following repository secrets:

Secret Name	Description
CLOUD_API_TOKEN	Your cloud provider API token (scoped to VM power actions if supported).
BUILD_VM_ID	The unique instance ID of your ADT Build Machine.


Step 3: Create the GitHub Actions Wake-Up Workflow

Create .github/workflows/wake-build-vm.yml in your repository. Below are examples for common VPS providers supported by Wintersys ADT.

Option A: DigitalOcean

yaml
name: Wake ADT Build Machine (SSL Check)

on:
  schedule:
    # Runs daily at 03:15 UTC
    - cron: '15 3 * * *'
  # Allows you to trigger a wake-up manually from the GitHub Actions tab
  workflow_dispatch:

jobs:
  wake-build-vm:
    runs-on: ubuntu-latest
    steps:
      - name: Power On Build Machine
        run: |
          curl -fsSL -X POST \
            -H "Authorization: Bearer ${{ secrets.CLOUD_API_TOKEN }}" \
            -H "Content-Type: application/json" \
            -d '{"type":"power_on"}' \
            "https://digitalocean.com{{ secrets.BUILD_VM_ID }}/actions"
Use code with caution.

Option B: Vultr

yaml
name: Wake ADT Build Machine (SSL Check)

on:
  schedule:
    - cron: '15 3 * * *'
  workflow_dispatch:

jobs:
  wake-build-vm:
    runs-on: ubuntu-latest
    steps:
      - name: Power On Build Machine
        run: |
          curl -fsSL -X POST \
            -H "Authorization: Bearer ${{ secrets.CLOUD_API_TOKEN }}" \
            -H "Content-Type: application/json" \
            "https://vultr.com{{ secrets.BUILD_VM_ID }}/start"
Use code with caution.

Option C: Linode (Akamai)

yaml
name: Wake ADT Build Machine (SSL Check)

on:
  schedule:
    - cron: '15 3 * * *'
  workflow_dispatch:

jobs:
  wake-build-vm:
    runs-on: ubuntu-latest
    steps:
      - name: Power On Build Machine
        run: |
          curl -fsSL -X POST \
            -H "Authorization: Bearer ${{ secrets.CLOUD_API_TOKEN }}" \
            -H "Content-Type: application/json" \
            "https://linode.com{{ secrets.BUILD_VM_ID }}/boot"
Use code with caution.

Option D: Hetzner Cloud

yaml
name: Wake ADT Build Machine (SSL Check)

on:
  schedule:
    - cron: '15 3 * * *'
  workflow_dispatch:

jobs:
  wake-build-vm:
    runs-on: ubuntu-latest
    steps:
      - name: Power On Build Machine
        run: |
          curl -fsSL -X POST \
            -H "Authorization: Bearer ${{ secrets.CLOUD_API_TOKEN }}" \
            -H "Content-Type: application/json" \
            "https://hetzner.cloud{{ secrets.BUILD_VM_ID }}/actions/poweron"
Use code with caution.

Testing Your Setup

1. Ensure your Build Machine is powered off in your cloud provider dashboard.
2. In GitHub, open the Actions tab, select Wake ADT Build Machine (SSL Check), and click Run workflow.
3. Verify in your cloud dashboard that the Build Machine powers on, stays online for roughly 30–60 seconds while checking certificates, and automatically powers back off.
4. Boot the Build Machine manually later and inspect /var/log/adt-ssl-bootcheck.log to confirm acme.sh executed cleanly.

Security & Cost Benefits

• Minimal Attack Surface: Your Build Machine remains completely unreachable over the network for over 99.8% of the day.
• Zero Webserver Bloat: Production webservers do not require acme.sh, Python/Certbot, or DNS provider API tokens.
• Reduced Hosting Costs: On cloud providers that bill hourly for running compute instances, running the Build Machine for ~2 minutes per day reduces compute costs to the minimum hourly increment (~30 hours/month instead of 730 hours/month).
If you'd like to tailor this document further, let me know:
• Which specific cloud providers you want included in the workflow examples
• Whether you want to include the SSH certificate distribution script (renew-ssl.sh) directly inside this guide


Yes, storing API tokens in GitHub Actions Secrets is generally safe for your use case—provided you follow strict scoping and repository hygiene rules.
GitHub encrypts secrets at rest using Libsodium sealed boxes before they ever reach GitHub's servers, and masks them automatically in workflow logs so they cannot be printed accidentally. However, because a workflow can still transmit a secret over the network if malicious code runs inside your pipeline, security comes down to limiting what that token can do and who can trigger the workflow.

Essential Safeguards to Keep It Safe

• Use a Private Repository: Never put operational infrastructure workflows in a public repository where forks or external pull requests could attempt to trigger runs.
• Apply Least Privilege (Scope Your Token): Do not put a full-access root cloud API key in GitHub Secrets.
	• Create a dedicated API token restricted only to the specific Build VM or to power_on / boot actions if your cloud provider supports granular permissions (e.g., Linode, DigitalOcean custom scopes, or AWS IAM policies).
	• That way, even in a worst-case compromise, an attacker could only turn your Build VM on—not destroy servers, read your DNS, or access backups.
• Restrict Workflow Triggers: Stick strictly to schedule and workflow_dispatch. Never use pull_request_target on workflows that access cloud credentials, as malicious PRs can exfiltrate secrets.
• Avoid Third-Party Actions: In your wake-up workflow, use standard curl pre-installed on ubuntu-latest rather than third-party marketplace actions (uses: someone/action@v1) that could introduce supply-chain risk.
• Use GitHub Environments for Extra Protection: Put your secrets inside a protected GitHub Environment (e.g., production) and restrict it to only run from the main branch.

When You Might Want an Alternative

If you ever expand to AWS, GCP, or Azure, you don't need to store static API tokens at all—you can use OpenID Connect (OIDC) so GitHub mints a short-lived token that expires in minutes. For VPS providers like DigitalOcean, Vultr, Linode, or Hetzner that rely on static bearer tokens, a tightly scoped token in a private repo is the standard, secure practice.
If you'd like to tighten the workflow further, let me know:
• Which cloud provider you're generating the token for (some have specific granular permission quirks)
• Whether you'd like a security best-practices section added to your ADT customer documentation
