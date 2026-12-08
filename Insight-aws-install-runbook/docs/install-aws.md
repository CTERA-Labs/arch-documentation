# Install a CTERA platform site on AWS from the CTERA Hub

**DRAFT until the rehearsal.** Remove this block and every `TO CONFIRM`
marker when the rehearsal on a clean GovCloud site (install kit, rehearsal
step) has run this document word for word. What the GovCloud install on the
`dojtest` site (2026-11-24 and 11-25) already proved is marked in the text;
what is not yet proven carries the marker:

- Step 1.4, the identity line and the Privileged console's permission check.
- Step 4.2, the Provisioner's `trust.auto.tfvars` and the cleanup of an earlier install.
- Step 6.4, the move to the real certificate.
- Step 7.2, the Portal side ([portal-integration-aws.md](portal-integration-aws.md)).
- macOS and Linux commands.

This runbook describes changes that are in review; it merges after them
(the `Next:` block of `init`, the VPC questions of `init`, the pause at the
end of the first `up`, a stored identity-provider secret not asked for
again, `up` asking for the secrets, Terraform refusing a range outside the
VPC at plan time, the Portal-side check scripts of Step 7.2) and after the hardening release
([the failure inventory](../docs/govcloud-install-hardening.md)).

**Audience:** the customer admin installing a CTERA platform site in their
own AWS account, from a laptop, using the CTERA Hub's "Install on your
cloud" page. GovCloud differences are called out in the steps and collected
in [Part 8](#part-8--aws-govcloud).

**Who does what.** The CTERA Hub gives you an enrollment key and the
download commands. `cteraops` (the install tool) enrolls the site and
installs the platform. **Terraform is run by you, or your infrastructure
team; `cteraops` never runs it.**

**How to use this runbook.** Follow the steps in order. Every step ends
with a **Check**; do not continue until it passes. Commands are shown for
Windows (PowerShell) and for macOS and Linux (bash). A step with no
second block is the same on both.

**The whole flow:**

0. Readiness gate: everything that takes days, started a week ahead.
1. Prepare: accounts, tools, `cteraops` and `cteraops doctor`, roles, address ranges, host names, certificate.
2. Enroll: an enrollment key from the Hub, then the bootstrapper starts `init`.
3. Answer `init`, then check the account.
4. Terraform: three applies. On a dual-network site (two ranges, reached
   through your Transit Gateway) the gateway's owner accepts the site's
   attachment after the third apply, and the third apply runs a second time ([Step 4.3](#step-43--a-dual-network-site-accept-the-attachment-and-apply-again)).
5. Connect: DNS, a route from the laptop, the certificate, two configuration files.
6. Install: `cteraops up`, `cteraops login`, `cteraops up` again, `cteraops verify`.
7. The first tenant, and the Portal.
8. AWS GovCloud: what differs.

Recovery for a run that stops is in [Part 9](#part-9--when-a-step-fails) and
the message table is at the end.

---

## Part 0 — Readiness gate

Answer every row **a week before the install day**. A row with a lead time
longer than a day is the one that moves the date. Print the table, fill in
the right column, and do not start Part 1 with an empty row you cannot
explain.

The **Prerequisite** column names the entry in
[prereqs-managed-aws.md](prereqs-managed-aws.md) that states the
requirement in full.

| # | What | Prerequisite | Owner | Lead time | Your answer |
|---|---|---|---|---|---|
| 0.1 | The target AWS account and region; for GovCloud with Bedrock, model access enabled twice: in the commercial account the GovCloud account is linked to, then in the GovCloud Bedrock console ([aws-govcloud-ai.md](aws-govcloud-ai.md)) | P-10, P-28 | AWS account owner | Days (model access) | |
| 0.2 | The vCPU quota: **120** for the platform, **152** with Content Services; `cteraops check-account` states the number for your answers | P-09 | AWS account owner | Days (a quota increase) | |
| 0.3 | The three tier roles, trusting every person who runs `cteraops` ([Step 1.4](#step-14--create-the-three-tier-roles)) | P-03, P-04, P-29 | IAM administrator | Hours | |
| 0.4 | The network: a free range for a built network, or the ids of the network you bring. A network that can route the site only a small range, through a Transit Gateway: row 0.12 | P-10, P-33 | Network team | Days | |
| 0.5 | The ranges allowed to reach the site: your users, the CTERA Portal's servers, **the VPN clients that will run `cteraops`** | P-10 | Network team | Hours | |
| 0.6 | Two host names, and the person who owns the DNS zone | P-22, P-23 | DNS owner | Days | |
| 0.7 | The certificate chain for both names, run through `cteraops cert prepare` ([Step 1.3](#step-13--install-cteraops-and-prepare-the-certificate), [certificates.md](certificates.md)) | P-24 | Certificate owner | Days | |
| 0.8 | The identity provider's sign-in application: issuer, client id, client secret, groups. Setting up the sign-in application in your identity provider is covered by separate guides (Okta, Microsoft Entra). It is out of scope for this runbook. Have the issuer, client ID, client secret and the admin and viewer groups ready before you start. For Okta, the platform's NAT addresses allowed to Okta. Not needed to install: a site installed with password sign-in adds it later with `cteraops sso apply` ([Step 6.5](#step-65--add-the-identity-provider-later)) | P-01, P-02, P-20 | Identity team | Days | |
| 0.9 | The AI endpoint's API key, or the Bedrock access of 0.1 | P-28 | AWS account owner, or the AI service's owner | Days | |
| 0.10 | The Portal: its build, its network path to the site, its S3 reach ([portal-integration-aws.md](portal-integration-aws.md)). For a Content Services tenant also: the cluster's path to the Portal and each DirectIO host, the tenant's sign-in application, and the Portal accounts and keys of P-37 | P-35, P-36, P-37 | Portal administrator | Days | |
| 0.11 | The people: who runs Terraform, who has admin credentials, who owns DNS, who answers for the network, who is on call on the day | P-08 | Installer | Days | |
| 0.12 | **A dual-network site only.** A /26 your network will route to the site, checked free ([Step 3.2](#a-dual-network-site-the-answers)); a Transit Gateway in a **different AWS account** than the site, shared with the site's account, that **already routes to your users', your administrators' and the Portal's networks** through a VPN or Direct Connect attachment on the gateway itself (a VPN on a virtual private gateway does not count: a Transit Gateway cannot use it); and the person who owns that gateway and will accept the site's attachment and add one static route after the third apply ([Step 4.3](#step-43--a-dual-network-site-accept-the-attachment-and-apply-again)) | P-38 | Network team; the Transit Gateway's owner | Days | |
| 0.13 | The owner of the two expiry dates: the sign-in application's client secret and the TLS certificate, each in an operational calendar with a name against it | P-05 | Installer | Hours | |
| 0.14 | **Tenant activation by mail only.** An SMTP relay and its connection details | P-27 | Network team | Days | |

**Check:** every row has an answer, and the rows with a lead time have a date.

**A dual-network site: check that the gateway reaches your networks (row
0.12).** In the gateway owner's account, list the static and propagated
routes of the route table the site's attachment will be associated with:

```
aws ec2 search-transit-gateway-routes --transit-gateway-route-table-id <route table id> --filters Name=state,Values=active,blackhole --query "Routes[].[DestinationCidrBlock,State,TransitGatewayAttachments[0].ResourceType]" --output table
```

Every range of row 0.5 and every Portal range appears in state `active`:
an on-premises range with the type `vpn`, `direct-connect-gateway` or
`connect`, a range in another AWS network with the type `vpc`. A range
that is missing has no path from the site; a range in state `blackhole`
has a route whose VPN tunnels are down. Fix either on your network before
the install day.

---

## Part 1 — Prepare

### Step 1.1 — Check what you need

**Who:** everyone who will run a console checks their own; the table below says which console needs what.

| What | Why |
|---|---|
| A CTERA Hub account in your organization, with the **Install on your cloud** page visible | The enrollment key. If the page is missing, ask CTERA to grant your organization the `install-on-cloud` feature. |
| A laptop: Python 3.10 to 3.15 with pip and venv; a desktop session (the site key is kept in the OS keystore) | The Operator console runs here (below) |
| AWS CLI v2 with the Session Manager plugin; Terraform 1.11 or later; an OpenSSH client | Terraform apply, and reaching the installation host. The Hub page does not list Terraform; you need it. |
| HTTPS from the laptop to the Hub and to the CTERA download host (`bundles-cdn-...`) | The bootstrapper, `cteraops` and the releases. Nothing else from CTERA; PyPI is not needed. |
| An AWS sign-in to the target account that stays valid for the whole install. Two kinds work: an SSO profile (`aws configure sso` once, then `aws sso login` in every new terminal), or the temporary access keys the AWS access portal shows for a role ("Access keys", the PowerShell or bash option), pasted into the terminal. Pasted keys expire after the role's session length and are not renewed: paste fresh ones before each long step (the third Terraform apply, 30 to 40 minutes; `cteraops up`, up to 2.5 hours). An expired key fails as `The security token included in the request is invalid`. A terminal that carries `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY` uses them instead of any profile. | Terraform and `cteraops` both use it |
| Admin credentials in the account, once, for the tier roles (Step 1.4) and the first Terraform apply (yours, or your IAM administrator's) | They create the roles every later step runs as (Step 1.4, Step 4.2) |
| The three AWS tier roles (admin, operator, ceremony), each with its access policy and a trust policy that lists the AWS sign-in of every person who runs `cteraops` | `init` asks for the role ARNs. `up` uses all three, the admin role first. Step 1.4 creates them; [aws-iam-config-guide.md](../aws-iam-config-guide.md) explains each permission. `cteraops check-account` checks them (Step 3.4). |
| The network of Part 0, row 0.4 | Terraform builds the VPC on it |
| The address ranges allowed to reach the site (your users, the CTERA Portal, the laptops that run `cteraops`) | The load balancer admits only these |
| Two host names for the site (users and admins) in a DNS zone you can change, and a TLS certificate that names both | `init` asks for the names (Step 3.2); Step 5.1 and Step 5.3 use them. The names cannot be changed after the install. |
| Your identity provider's sign-in application: its issuer, its client id and its client secret | Admin sign-in. `init` asks for the issuer and the client id (Step 3.2); `up` asks for the secret (Step 6.1). Not needed when the site signs in with its own password database. |
| The API key of your AI endpoint, or Bedrock model access | Every site has an AI route. `up` asks for the key (Step 6.1). |

**Three consoles, not one laptop.** When one AWS sign-in may do everything,
every command runs in one console. On most customer sites three sign-ins
share the work, and each step names the console it runs in:

| Console | Its AWS sign-in | Needs | Runs |
|---|---|---|---|
| **Privileged** | An IAM administrator | AWS CLI v2, Terraform 1.11 or later, HTTPS to the Terraform registry (`registry.terraform.io`, `releases.hashicorp.com`) | The permission check and the tier roles (Step 1.4); the first apply (Step 4.2) |
| **Provisioner** | Any sign-in the provisioner role trusts | AWS CLI v2, Terraform 1.11 or later, HTTPS to the Terraform registry (`registry.terraform.io`, `releases.hashicorp.com`) | The second and third applies (Step 4.2), and Step 4.3 |
| **Operator** | Any sign-in the three tier roles trust | AWS CLI v2 with the Session Manager plugin, an OpenSSH client, `cteraops`, HTTPS to the Hub and the download host | Everything else: `init`, `check-account`, `up`, `login`, `verify`, the tenant |

These are not necessarily three machines, or three people. They can be
three PowerShell consoles on one laptop, each signed in differently (for
example a different `AWS_PROFILE` in each), or a single console when one
sign-in may do all three. What matters is which sign-in the console carries
when a step runs: `aws sts get-caller-identity` shows it. Each console keeps
its own variables, so a block that sets `$Prefix` runs in the console that
uses it later. The Operator console does not need Terraform.

Every step starts with a **Who:** line: one of the three consoles, or one
of the owners of Part 0 (network team, DNS owner, the Transit Gateway's
owner, certificate owner, Portal administrator), who works in their own
tools. The installer is the person at the Operator console.

The flow across the three:

1. Operator console and Provisioner console: each prints its identity line (Step 1.4).
2. Operator console: installs `cteraops`, prepares the certificate, chooses the prefix (Step 1.3).
3. Privileged console: checks its own permissions, then creates the three tier roles, trusting the Operator's identity (Step 1.4).
4. Operator console: `init`, `check-account` (Part 3). Hands the `terraform` folder to the Privileged and Provisioner consoles.
5. Privileged console: the first apply, trusting the Provisioner's identity. Keeps its state file (Step 4.2).
6. Provisioner console: the second and third applies. Keeps the state file of the second. Reports the load balancer's name (Step 4.2).
7. A dual-network site: the Transit Gateway's owner accepts the attachment; the Provisioner console applies again (Step 4.3).
8. The DNS owner creates the records (Step 5.1); the network team opens the routes and the firewall (Step 5.2).
9. Operator console: `check-account` again, `up`, sign-in, `verify` (Part 6), the tenant (Step 7.1).
10. The Portal administrator connects the Portal (Step 7.2).

None of what travels between them is a secret:

| From | To | What | When |
|---|---|---|---|
| Operator, Provisioner | Privileged | Their identity lines; the prefix | Before Step 1.4 |
| Operator | Privileged, Provisioner | The `terraform` folder | After `init` |
| Privileged | Operator | `bootstrap-provisioner/terraform.tfstate`, `trust.auto.tfvars` | After the first apply |
| Provisioner | Operator | `bootstrap-state/terraform.tfstate`, the load balancer's name | After the third apply |

**Check:** in each console, `aws --version` prints a version and
`aws sts get-caller-identity --query Account` prints the target account;
`terraform version` prints 1.11 or later in the Privileged and Provisioner
consoles, and there `curl.exe -sI https://registry.terraform.io/.well-known/terraform.json`
(`curl -sI` on macOS and Linux) prints a status of `200`: the first
`terraform init` downloads the AWS provider from it;
`python --version` (or `py --version`) and `ssh -V` print one in the
Operator console.
Step 1.3 runs `cteraops doctor`, which checks all of this again.

### Step 1.2 — Make an empty folder for the site

**Who:** the installer, in the Operator console.

`init` writes the site's files into the **current folder**, without asking,
and every later command finds the site by reading `cteraops.yaml` there.
Use one empty folder per site, and run every command from it.

Windows:

```powershell
mkdir C:\ctera\my-site
cd C:\ctera\my-site
```

macOS and Linux:

```bash
mkdir -p ~/ctera/my-site && cd ~/ctera/my-site
```

**Check:** the folder is empty, and it is not your home folder.

### Step 1.3 — Install `cteraops` and prepare the certificate

**Who:** the installer, in the Operator console, with the files your certificate authority sent.

`init` asks for the certificate's CA bundle (Step 3.2), and only
`cteraops cert prepare` makes it. Install `cteraops` first, without
starting `init`, then prepare the certificate. Do this days ahead: a
certificate that `cert prepare` refuses goes back to your authority.

1. Download the bootstrapper into the site folder. The Hub's **Install on
   your cloud** page (Step 2.1) shows the exact command for your operating
   system.

   Windows (PowerShell):

   ```powershell
   curl.exe -fsSLO https://<download host>/public/ctera-bootstrap.py
   ```

   (PowerShell without `curl.exe`:
   `Invoke-WebRequest -Uri https://<download host>/public/ctera-bootstrap.py -OutFile ctera-bootstrap.py`.
   In PowerShell, plain `curl` is a different command and rejects these
   flags.)

   macOS and Linux:

   ```bash
   curl -fsSLO https://<download host>/public/ctera-bootstrap.py
   ```

2. Install `cteraops` only:

   Windows:

   ```powershell
   py ctera-bootstrap.py --install-only --latest
   ```

   macOS and Linux:

   ```bash
   python3 ctera-bootstrap.py --install-only --latest
   ```

   It ends with `cteraops <version> for platform release <release> is
   installed`. Write the release down: Step 2.2 and Step 6.1 use the same
   one (`--version <release>` in place of `--latest` when a newer release
   appeared in between).
3. Put `cteraops` on the PATH, once. The bootstrapper installs it in
   `%USERPROFILE%\.ctera\bin`, which Windows does not search, and prints a
   PowerShell command for it. Run it once, then open a new terminal
   (windows that are already open keep the old PATH):

   ```powershell
   [Environment]::SetEnvironmentVariable("Path", "$env:USERPROFILE\.ctera\bin;" + [Environment]::GetEnvironmentVariable("Path", "User"), "User")
   ```

   In Command Prompt, run that line in a PowerShell window, or call the tool
   by its full path: `%USERPROFILE%\.ctera\bin\cteraops`.

   On macOS and Linux add the folder to your shell's startup file, then open
   a new terminal:

   ```bash
   echo 'export PATH="$HOME/.ctera/bin:$PATH"' >> ~/.bashrc    # ~/.zshrc on macOS
   ```

   Another `cteraops` earlier on the PATH shadows the launcher: an older
   release answers `unrecognized arguments: --version`, and a copy installed
   with `pip` (for example from a source checkout) answers `--version` with
   its own version, such as `0.0.0.dev0`. `cteraops doctor` (next) names the
   file that wins. To see every copy in order (Windows):
   `Get-Command cteraops -All | Select-Object Source`; the first one must be
   `...\.ctera\bin\cteraops.cmd`. macOS and Linux: `which -a cteraops`.
4. Check the laptop, in the new terminal. Before `init` the folder has no
   `cteraops.yaml`, so name the cloud:

   ```
   cteraops --cloud aws doctor
   ```

   The first line must read `cloud=aws`: without `--cloud aws`, `cteraops`
   takes its default cloud, Azure, and runs Azure's checks. It reads and
   changes nothing. It checks Python, the AWS CLI (v2), the
   Session Manager plugin, Terraform and `ssh`, which `cteraops` is first on
   the PATH, that this terminal has an AWS sign-in and a region (and which
   partition it is), that local port 443 is free, that the hosts file has no
   leftover line for the platform's names, that Playwright and its browser
   are installed (`verify-admin` runs a headless browser), and that the
   laptop does not go to sleep during a run. Every row is PASS or WARN, and
   you understand each WARN; a FAIL names the fix. `cteraops up` runs the
   same checks first and stops on a FAIL.
5. Prepare the certificate, from the site folder. Name both host names:
   before `init` the site has none to check against.

   ```
   cteraops cert prepare --from <the zip, folder or files> --key <key file> --host <admin host> --host <user host>
   ```

   Keep the private key **outside** the site folder (for example in a
   folder of your own under your home folder), and give its full path.

   **A chain whose top is not self-signed.** Some authorities send a chain
   that ends with a certificate signed by another root, which they do not
   include (Let's Encrypt: the chain ends with `Root YR`, signed by
   `ISRG Root X1`). Download that root from the authority's site and give
   it as one more `--from` path:

   ```
   cteraops cert prepare --from <chain file> <root file> --key <key file> --host <admin host> --host <user host>
   ```

   Use the root the CTERA Portal's Java runtime trusts: for Let's Encrypt,
   `ISRG Root X1`.

   **No certificate yet.** When your authority's certificate is not ready
   on install day, install with a temporary one and move to the real one
   after the install ([Step 6.4](#step-64--move-to-the-real-certificate)).
   Make a temporary root and a certificate for both host names that it
   signs, in a folder of your own outside the site folder (OpenSSL 3.0 or
   later; Git for Windows includes it but does not put it on the PATH: in
   PowerShell, `Set-Alias openssl "C:\Program Files\Git\mingw64\bin\openssl.exe"`
   first):

   ```
   openssl req -x509 -newkey rsa:2048 -nodes -keyout root.key -out root.crt -days 3650 -subj "/O=<your organization>/CN=<site> install root CA" -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
   openssl req -x509 -newkey rsa:2048 -nodes -keyout tls.key -out leaf.crt -days 397 -subj "/CN=<admin host>" -CA root.crt -CAkey root.key -addext "subjectAltName=DNS:<admin host>,DNS:<user host>" -addext "basicConstraints=critical,CA:FALSE" -addext "keyUsage=critical,digitalSignature,keyEncipherment" -addext "extendedKeyUsage=serverAuth"
   openssl verify -CAfile root.crt leaf.crt
   cteraops cert prepare --from leaf.crt root.crt --key tls.key --host <admin host> --host <user host>
   ```

   `openssl verify` prints `leaf.crt: OK`. The two host names go in
   `subjectAltName`, the only place browsers and the platform read them;
   the `CN` is a label, and the root's subject can be anything. Use exactly
   the names you give `init` and the DNS records (Step 5.1): lowercase, no
   `https://`, no port. They cannot be changed after the install. With
   `--host` for both names and `--key`, `cert prepare` checks that both
   names are covered (a wildcard such as `*.<your domain>` counts), that the
   key matches the leaf, that a self-signed root anchors the chain, and that
   at least 30 days remain (a warning under 60; the leaf above is valid for
   397). Give `cert prepare` the full paths. The temporary root is then `sso.caBundle` (Step 5.3): browsers
   warn on the site until Step 6.4, and the CTERA Portal's Java runtime
   must trust this root to connect to the site before then (Step 7.2).

**Check:** `cteraops --version` prints the version item 2 installed,
`cteraops doctor` has no FAIL, and `cert prepare` ends with no FAIL, a `root:` line naming a self-signed root,
and `wrote cert-prepared\tls.crt` and `wrote cert-prepared\ca-bundle.pem`
(`cert-prepared/` on macOS and Linux). Without `--host` it prints `no
hostnames to check`: run it again with both names.

### Step 1.4 — Create the three tier roles

**Who:** your IAM administrator, in the Privileged console. First the Operator console and the Provisioner console each print one line for them.

Your IAM administrator does this once, in the Privileged console, before
`init`: `init` asks for the three role ARNs. Each role has a **trust
policy** (who may assume it) and one inline **access policy** named
`platform-operator-access` (finding the installation host, opening its
channel, the cluster's connection facts, the two load-balancing reads
verification needs, and the site's bundle store). The admin role adds the
root channel of the host setup. [aws-iam-config-guide.md](../aws-iam-config-guide.md)
explains each permission.

**TO CONFIRM** with the rehearsal: the identity line and the permission
check below.

**First, print the identity line (Operator console, then Provisioner
console).** Run the block in each console. It prints one line.

Windows (PowerShell):

```powershell
$Caller = aws sts get-caller-identity --query Arn --output text
if ($Caller -match ':assumed-role/([^/]+)/') { $Me = aws iam get-role --role-name $Matches[1] --query Role.Arn --output text } else { $Me = $Caller }
"Identity: $Me"
```

macOS and Linux (bash):

```bash
CALLER=$(aws sts get-caller-identity --query Arn --output text)
ROLE=$(printf '%s' "$CALLER" | sed -n 's#.*:assumed-role/\([^/]*\)/.*#\1#p')
if [ -n "$ROLE" ]; then ME=$(aws iam get-role --role-name "$ROLE" --query Role.Arn --output text); else ME=$CALLER; fi
echo "Identity: $ME"
```

Give both lines to the person at the Privileged console, and say which is
which. They are not secrets. When one console is all three, the two lines
are the same and nothing is handed over.

**Check:** each line contains `:role/` or `:user/`, never
`:assumed-role/`. An empty line means this sign-in may not read IAM roles:
give the output of `$Caller` (`CALLER`) instead, and the Privileged console
runs the `get-role` with the role name between its two slashes.

**Then check that the Privileged console may create the roles and run the
first apply.** Type the prefix (the one the Operator will give `init`); the
rest is copied as it is. Keep this console open for the rest of this step
and for the first apply of Step 4.2.

Windows (PowerShell):

```powershell
$Prefix    = "<prefix>"
$Caller    = aws sts get-caller-identity --query Arn --output text
$Account   = aws sts get-caller-identity --query Account --output text
$Partition = $Caller.Split(":")[1]
if ($Caller -match ':assumed-role/([^/]+)/') { $Me = aws iam get-role --role-name $Matches[1] --query Role.Arn --output text } else { $Me = $Caller }
$Iam = "arn:${Partition}:iam::${Account}"
"Account $Account, partition $Partition, you are $Me"
aws iam simulate-principal-policy --policy-source-arn $Me --action-names iam:CreateRole iam:TagRole iam:PutRolePolicy iam:UpdateAssumeRolePolicy iam:GetRole --resource-arns "$Iam`:role/$Prefix-tier-admins" "$Iam`:role/$Prefix-tier-operators" "$Iam`:role/$Prefix-tier-ceremony" --query "EvaluationResults[].[EvalActionName,EvalResourceName,EvalDecision]" --output table
aws iam simulate-principal-policy --policy-source-arn $Me --action-names iam:CreateRole iam:TagRole iam:AttachRolePolicy iam:GetRole iam:ListRolePolicies iam:ListAttachedRolePolicies --resource-arns "$Iam`:role/$Prefix-platform-provisioner" --query "EvaluationResults[].[EvalActionName,EvalDecision]" --output table
$Policies = "provisioner-infra","provisioner-delegation","provisioner-iam","provisioner-boundary","workload-boundary" | ForEach-Object { "$Iam`:policy/$Prefix-platform-$_" }
aws iam simulate-principal-policy --policy-source-arn $Me --action-names iam:CreatePolicy iam:TagPolicy iam:GetPolicy iam:GetPolicyVersion iam:ListPolicyVersions iam:CreatePolicyVersion iam:DeletePolicyVersion --resource-arns $Policies --query "EvaluationResults[].[EvalActionName,EvalResourceName,EvalDecision]" --output table
terraform version
```

macOS and Linux (bash):

```bash
PREFIX="<prefix>"
CALLER=$(aws sts get-caller-identity --query Arn --output text)
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
PARTITION=$(printf '%s' "$CALLER" | cut -d: -f2)
ROLE=$(printf '%s' "$CALLER" | sed -n 's#.*:assumed-role/\([^/]*\)/.*#\1#p')
if [ -n "$ROLE" ]; then ME=$(aws iam get-role --role-name "$ROLE" --query Role.Arn --output text); else ME=$CALLER; fi
IAM="arn:$PARTITION:iam::$ACCOUNT"
echo "Account $ACCOUNT, partition $PARTITION, you are $ME"
aws iam simulate-principal-policy --policy-source-arn "$ME" --action-names iam:CreateRole iam:TagRole iam:PutRolePolicy iam:UpdateAssumeRolePolicy iam:GetRole --resource-arns "$IAM:role/$PREFIX-tier-admins" "$IAM:role/$PREFIX-tier-operators" "$IAM:role/$PREFIX-tier-ceremony" --query "EvaluationResults[].[EvalActionName,EvalResourceName,EvalDecision]" --output table
aws iam simulate-principal-policy --policy-source-arn "$ME" --action-names iam:CreateRole iam:TagRole iam:AttachRolePolicy iam:GetRole iam:ListRolePolicies iam:ListAttachedRolePolicies --resource-arns "$IAM:role/$PREFIX-platform-provisioner" --query "EvaluationResults[].[EvalActionName,EvalDecision]" --output table
POLICIES=$(for p in provisioner-infra provisioner-delegation provisioner-iam provisioner-boundary workload-boundary; do printf '%s ' "$IAM:policy/$PREFIX-platform-$p"; done)
aws iam simulate-principal-policy --policy-source-arn "$ME" --action-names iam:CreatePolicy iam:TagPolicy iam:GetPolicy iam:GetPolicyVersion iam:ListPolicyVersions iam:CreatePolicyVersion iam:DeletePolicyVersion --resource-arns $POLICIES --query "EvaluationResults[].[EvalActionName,EvalResourceName,EvalDecision]" --output table
terraform version
```

**Check:** the first line names the site's account (in GovCloud the
partition is `aws-us-gov`), every row of the three tables ends with
`allowed`, and Terraform is 1.11 or later. A row with any other word names
the permission to get before the install day. If the command itself is
refused, the missing permission is `iam:SimulatePrincipalPolicy`. The
tables cannot show one rule: an organization that only lets you create
roles carrying a permissions boundary. If yours has it, tell CTERA before
the install day.

The values the roles need:

| Value | Where it comes from |
|---|---|
| `<prefix>` | The naming prefix the Operator will give `init` (at most 8 characters) |
| The account and the partition | The Privileged console's sign-in (the block above); never typed |
| The trusted principals | The Operator console's identity line (above): the IAM role (or IAM user) of every person who runs `cteraops`. With AWS SSO it is the permission set's role (`aws iam list-roles --path-prefix /aws-reserved/sso.amazonaws.com/ --query "Roles[].Arn" --output text` lists them). Never a signed-in session's ARN (`...:assumed-role/...`): it ends with the session. |

Name the roles as you like, outside the range `<prefix>-platform-` (the
provisioner role may change names in that range). The commands use
`<prefix>-tier-admins`, `<prefix>-tier-operators` and
`<prefix>-tier-ceremony`.

**Check that the roles do not exist yet** (Privileged console, after the
block above):

```powershell
foreach ($t in "admins","operators","ceremony") { aws iam get-role --role-name "$Prefix-tier-$t" --query Role.Arn --output text 2>$null }
```

```bash
for t in admins operators ceremony; do aws iam get-role --role-name "$PREFIX-tier-$t" --query Role.Arn --output text 2>/dev/null; done
```

Nothing may print. A role ARN means the role already exists: do not create
it again; give its ARN to `init` and let Step 3.4 check it.

**Then create the roles.** Windows (PowerShell), in the same console; fill
in the first line, the rest is copied as it is:

```powershell
$Operator = "arn:aws-us-gov:iam::123456789012:role/OperatorRole"
$Trusted = "`"$Operator`""
$Bucket = "arn:${Partition}:s3:::$Prefix-platform-bundle-$Account"
$Common = '"eks:DescribeCluster","ec2:DescribeInstances","ssm:StartSession","ec2-instance-connect:SendSSHPublicKey","elasticloadbalancing:DescribeTargetGroups","elasticloadbalancing:DescribeTargetHealth"'
function Write-Policy($Path, $Actions) {
  [IO.File]::WriteAllText($Path, "{`"Version`":`"2012-10-17`",`"Statement`":[{`"Effect`":`"Allow`",`"Action`":[$Actions],`"Resource`":`"*`"},{`"Effect`":`"Allow`",`"Action`":[`"s3:ListBucket`"],`"Resource`":`"$Bucket`"},{`"Effect`":`"Allow`",`"Action`":[`"s3:GetObject`",`"s3:PutObject`",`"s3:DeleteObject`"],`"Resource`":`"$Bucket/*`"}]}")
}
Write-Policy "$PWD\operator-access.json" $Common
Write-Policy "$PWD\admin-access.json" "$Common,`"ssm:SendCommand`",`"ssm:GetCommandInvocation`""
[IO.File]::WriteAllText("$PWD\tier-trust.json", "{`"Version`":`"2012-10-17`",`"Statement`":[{`"Effect`":`"Allow`",`"Principal`":{`"AWS`":[$Trusted]},`"Action`":`"sts:AssumeRole`"}]}")
foreach ($pair in "admins:admin","operators:operator","ceremony:operator") {
  $tier, $policy = $pair.Split(":"); $role = "$Prefix-tier-$tier"
  aws iam create-role --role-name $role --assume-role-policy-document "file://$PWD\tier-trust.json" --tags Key=ctera-site,Value=$Prefix-platform-eks --query Role.Arn --output text
  aws iam put-role-policy --role-name $role --policy-name platform-operator-access --policy-document "file://$PWD\$policy-access.json"
}
```

`$Operator` is the identity line the Operator console printed. Replace
only the text between the quotes. When this console is also the Operator,
use `$Trusted = "`"$Me`""`. For more trusted principals, set `$Trusted` to
them, separated by commas, each in double quotes:
`$Trusted = '"arn:...:role/<first>","arn:...:role/<second>"'`.

macOS and Linux (bash), in the same terminal as the permission check
(`OPERATOR` as above; `TRUSTED="\"$ME\""` when this console is also the
Operator):

```bash
OPERATOR="arn:aws-us-gov:iam::123456789012:role/OperatorRole"
TRUSTED="\"$OPERATOR\""
BUCKET="arn:$PARTITION:s3:::$PREFIX-platform-bundle-$ACCOUNT"
COMMON='"eks:DescribeCluster","ec2:DescribeInstances","ssm:StartSession","ec2-instance-connect:SendSSHPublicKey","elasticloadbalancing:DescribeTargetGroups","elasticloadbalancing:DescribeTargetHealth"'
policy() { printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Action":[%s],"Resource":"*"},{"Effect":"Allow","Action":["s3:ListBucket"],"Resource":"%s"},{"Effect":"Allow","Action":["s3:GetObject","s3:PutObject","s3:DeleteObject"],"Resource":"%s/*"}]}' "$1" "$BUCKET" "$BUCKET" > "$2"; }
policy "$COMMON" operator-access.json
policy "$COMMON,\"ssm:SendCommand\",\"ssm:GetCommandInvocation\"" admin-access.json
printf '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"AWS":[%s]},"Action":"sts:AssumeRole"}]}' "$TRUSTED" > tier-trust.json
for pair in admins:admin operators:operator ceremony:operator; do
  role="$PREFIX-tier-${pair%%:*}"
  aws iam create-role --role-name "$role" --assume-role-policy-document file://tier-trust.json --tags Key=ctera-site,Value="$PREFIX-platform-eks" --query Role.Arn --output text
  aws iam put-role-policy --role-name "$role" --policy-name platform-operator-access --policy-document "file://${pair##*:}-access.json"
done
```

Each `create-role` prints the role's ARN: these are your answers to
`init` (Step 3.2). Keep the three policy files: `check-account` compares
the roles with the same policy (Step 3.4). The bundle store does not exist
yet; a policy may name it before it exists.

Trust that should end on a date (P-04: granted for the install window and
removed after) adds a condition to the trust statement:
`"Condition":{"DateLessThan":{"aws:CurrentTime":"<YYYY-MM-DD>T00:00:00Z"}}`.
`check-account` and `up` then fail on that date with `assuming ... was
refused for your sign-in`.

**Check (Operator console):** each role can be assumed. Type the prefix;
the rest is computed from the sign-in:

```powershell
$Prefix    = "<prefix>"
$Account   = aws sts get-caller-identity --query Account --output text
$Partition = (aws sts get-caller-identity --query Arn --output text).Split(":")[1]
foreach ($t in "admins","operators","ceremony") { aws sts assume-role --role-arn "arn:${Partition}:iam::${Account}:role/$Prefix-tier-$t" --role-session-name check --query AssumedRoleUser.Arn --output text }
```

```bash
PREFIX="<prefix>"
ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
PARTITION=$(aws sts get-caller-identity --query Arn --output text | cut -d: -f2)
for t in admins operators ceremony; do aws sts assume-role --role-arn "arn:$PARTITION:iam::$ACCOUNT:role/$PREFIX-tier-$t" --role-session-name check --query AssumedRoleUser.Arn --output text; done
```

It prints three lines, each ending `/check`. A new trust policy can take a
minute to apply: a refusal right after `create-role` needs a second try.

`check-account` (Step 3.4) judges the roles' access policy with
`iam:SimulatePrincipalPolicy`. An Operator sign-in without it gets a WARN
on the tier role rows (`your sign-in cannot simulate its policy`) and on
the `provisioner role` row once it exists (`cannot judge it`), and the
bundle store access is not tested before `up`. Either give the Operator
sign-in `iam:SimulatePrincipalPolicy`, `iam:GetRole` and
`iam:GetRolePolicy`, or run `check-account` once from a console that has
them.

---

## Part 2 — Enroll the site

### Step 2.1 — Create the enrollment key on the Hub

**Who:** the installer, in a browser signed in to the CTERA Hub.

1. Sign in to the Hub and select your organization.
2. Open **Install on your cloud**.
3. Under **Enroll to service**, click **Create**. (A key already shown can
   be used as it is. **Regenerate** replaces it, and the old key stops
   working at once.)
4. Copy the key with the page's copy button.

One key per organization, valid for one week; any number of sites can be
enrolled with it in that week.

**Check:** the page shows a key and its expiry date.

### Step 2.2 — Run the bootstrapper

**Who:** the installer, in the Operator console.

Have the CA bundle of Step 1.3 ready: `init` asks for its path. Use the
release Step 1.3 installed: `--latest` when no newer release appeared
since, otherwise `--version <release>`.

Windows:

```powershell
py ctera-bootstrap.py --enrollment-key - --latest
```

macOS and Linux:

```bash
python3 ctera-bootstrap.py --enrollment-key - --latest
```

It asks `Enrollment key:`. Paste the key and press Enter; nothing is shown
while you paste. Then it installs `cteraops` for the release (from files it
downloads; no PyPI), puts the `cteraops` launcher in
`%USERPROFILE%\.ctera\bin` (`~/.ctera/bin` on macOS and Linux), and starts
`cteraops init` in the current folder (Part 3).

**Check:** it prints `cteraops <version> installed` (`cteraops <version>
is already installed` after Step 1.3) and then asks `The site's cloud (aws
or azure):`.

**To start `init` again** (a wrong answer, or Ctrl+C): `init` has no step
back. Stop it with Ctrl+C. Until its last line (`Site enrolled: ...`) it
has enrolled nothing, but its first answers already wrote `cteraops.yaml`
and an empty `.cteraops` folder. Remove both, then run the same command
again:

```powershell
Remove-Item cteraops.yaml, .cteraops -Recurse
```

(macOS and Linux: `rm -r cteraops.yaml .cteraops`.) Never do this after
`Site enrolled:`: to change an answer then, use `cteraops configure-tf`
(Step 3.3).

**One laptop, several sites.** `cteraops` keeps one copy per platform
release, and the last one installed is the one plain `cteraops` commands
run. Each site folder records its own release; after working on another
site, `cteraops login` in this site's folder (once the site is installed)
or `--version <release>` on `init` and `up` selects this site's release
again.

**If it says** `ERROR: the enrollment key is not valid: copy it again from
the CTERA hub's Enroll to service section`: the paste was incomplete or
carried a space, or the key expired. Copy it again with the page's copy
button and re-run the same command.

**If it says** `site: default (no cteraops.yaml) (cloud=azure/public ...)`
before the first question: no `cteraops.yaml` is in the current folder.
That is normal on a first run, but if you are not in your site folder,
stop (Ctrl+C) and go to it first.

---

## Part 3 — Answer `init`

### Step 3.1 — What `init` does

**Who:** the installer, in the Operator console. The answers come from Part 0, from the owner of each row.

`init` asks the questions in Step 3.2, then writes `cteraops.yaml`,
`terraform.tfvars`, `backend.hcl` and `customer-config.yaml` (the site's
answers file), enrolls the site (a new site key in the OS keystore,
registered with the CTERA bundle service using your enrollment key), and
downloads the Terraform for your cloud into `terraform/`.

The **prefix** and the **AWS account** are fixed once the site is enrolled.
Another prefix or account is another site, and needs `init` in a new
folder.

`init` never replaces a `customer-config.yaml` that is already in the
folder. `--force` replaces it and keeps the previous one as
`customer-config.yaml.bak`. `init` never asks for a secret: `cteraops up`
asks for those (Step 5.3 and Step 6.1).

### Step 3.2 — The answers

**Who:** the installer, in the Operator console.

| Question | Answer |
|---|---|
| The site's cloud | `aws` |
| Cloud environment | `public`; `usgovernment` for AWS GovCloud |
| Naming prefix | Your choice: at most 8 characters |
| AWS account, region | Your target account and region |
| Provisioner role | Accept the default |
| Cluster admin principals | The ARN of the **admins** role only (Step 1.4), for example `arn:aws:iam::<account>:role/<prefix>-tier-admins`. In GovCloud ARNs start `arn:aws-us-gov:`. The question takes a comma-separated list; do not put the other two roles here. |
| Day-2 operator principals | The ARN of the **operators** role. An empty answer makes the admins role the operator too. |
| Maintenance (ceremony) principals | The ARN of the **ceremony** role. An empty answer makes the admins role the ceremony role too. |
| Node groups | Press Enter for each, unless CTERA gave you other sizes. The size shown is the default for the region: in GovCloud `init` asks the region which sizes it offers and proposes one it does. A size you type that the region does not offer is refused, with the nearest name that is offered. |
| Network | `create` (Terraform builds a VPC) or `byo` for your own network with its ids |
| Network layout (`create` only) | `single`, the default: one VPC range. `dual`: your network can route only a small range to the site and reaches it through your Transit Gateway; the VPC then has a routable /26 and an internal range. A `dual` site asks its own questions: [A dual-network site: the answers](#a-dual-network-site-the-answers) replaces the four rows marked *one range* |
| VPC range (`create`, one range) | Your free range. Press Enter for the default, `10.100.0.0/16`. |
| Node subnets (`create`, one range) | Three, on one line, separated by commas, one per availability zone, inside the VPC range. For a /16 VPC range `init` offers a default layout; for any other size you type them. |
| Endpoint subnet, bastion subnet (`create`, one range) | One range each, inside the VPC range. Offered by default for a /16. |
| Route to your identity provider | `none` if you do not use single sign-on. With Microsoft Entra: `route/nat`, then the Entra cloud. With Okta: `route/nat`, and give Okta the NAT addresses to allow (the Okta guide, "Where the call comes from"). A dual-network site takes `none` or `route/customer` only. |
| Claude on Amazon Bedrock for the tenants' AI services (asked unless `init` was given `--bedrock` or `--no-bedrock`) | `yes` when the tenants use Claude on Amazon Bedrock in this account (row 0.1: model access enabled, the data retention mode `none`, and Bedrock allowed across the inference profiles' geography; `eu-*` and `us-*` regions and AWS GovCloud only); otherwise `no` |
| Route to the AI endpoint | `route/nat`, or `route/customer` when your own network reaches your AI service. On a site that uses Claude on Amazon Bedrock the route is the private endpoint; the AI endpoint route may then be `none`. **`none` with no Bedrock is refused**: the first tenant does not become healthy without AI. `--allow-no-ai` accepts it knowingly. A dual-network site takes `none` or `route/customer` only. |
| NAT subnet (asked with `route/nat`, one range) | A free /28 inside the VPC range you answered. The question shows an example for your range. |
| Exposure | `nlb`, then **all ranges on one line, separated by commas**: your users' networks, **the CTERA Portal's servers, and the networks the people running `cteraops` connect from** (a VPN pool included), for example `192.168.0.0/16,10.212.134.0/24`. An empty answer admits the site's own VPC only. A dual-network site is always `nlb` and the ranges are required: an empty answer is refused. |
| Your organization's short name | A short name for the site's owner, for example `acme` |
| Admin hostname, user hostname | The two host names from Part 0: two different names, no `https://`, no port. **They cannot be changed after the install.** |
| AI endpoint (asked unless the AI route is `none`) | The https address of your AI endpoint |
| Identity provider issuer and client ID (asked unless the identity-provider route is `none`) | Your sign-in application's own issuer, as your identity provider shows it, and its client id. With Microsoft Entra the issuer has the form `https://login.microsoftonline.com/<your directory id>/v2.0`. With Okta it is the **authorization server's** issuer, `https://<org>.okta.com/oauth2/<id>`, **not** `https://<org>.okta.com`: the organization address cannot carry the roles claim, and `check-account` fails it. |
| Admin and viewer groups and users | Who is a platform admin and who is a viewer: the group values your identity provider sends (with Microsoft Entra, the application roles; with Okta, the groups claim of the authorization server) and user emails. At least one admin. |
| Do you supply your own certificate | `yes` when you bring a TLS certificate for the two host names; then the path of the **CA bundle** (`cert-prepared\ca-bundle.pem` from Step 1.3): the **self-signed root** that anchors the chain, **required even when a public authority issued the certificate**, because the platform's own components trust only the platform's bundle plus this one, never the system store ([certificates.md](certificates.md)). The file holds certificates only: a file that also holds a private key is refused. |
| Will the site run Content Services tenants (asked unless the identity-provider route is `none`) | `no`, unless you run them; with `yes`, the issuer of the identity provider those users sign in with |

`init` refuses a range that lies outside the VPC range or overlaps another
one (`<range> is outside the VPC range <vpc range>`, `<range> overlaps the
<other subnet>`) and asks again.

`init` warns that `route/nat` for the identity provider and for the AI
endpoint opens a NAT door narrowed to published address ranges. That is
expected. Production sites reach their AI service through their own network
(`route/customer`) or through Bedrock.

**Check:** the folder holds `cteraops.yaml`, `terraform.tfvars`,
`backend.hcl`, `customer-config.yaml`, `.cteraops/release-keys.json` and a
`terraform/` folder, and `init` printed:

```
Wrote ...terraform.tfvars
Wrote ...backend.hcl
Recorded tierRoles, resourcePrefix, cloudAccount in ...cteraops.yaml
Wrote ...customer-config.yaml (the site's answers file)
Site enrolled: customer <id>, site <prefix> in <account>, key ...
Reference terraform: eks-reference-impl-<version>.tar.gz in ...terraform
```

`init` ends with a `Next:` block that lists the three Terraform applies, in
order. They are Step 4.2. Do Steps 3.3, 3.4 and 4.1 first.

#### A dual-network site: the answers

Answer `dual` to *Network layout* when your network cannot give the site a
large range it can route and reaches the site through a Transit Gateway.
The build then creates one VPC with a **routable range**, a /26 your network
knows, and an **internal range** your network never sees; the load
balancer, three private NAT gateways and the Transit Gateway attachment sit
in the routable range, and the nodes, pods, private endpoints and the
installation host sit in the internal range. [networking.md](../docs/networking.md)
describes the layout and the paths, and prerequisite P-38 in
[prereqs-managed-aws.md](prereqs-managed-aws.md) lists what your network
team provides. A VPC you bring (`byo`) is never a dual-network site: `init`
refuses the pair.

`init` asks these questions in place of the four rows marked *one range*:

| Question | Answer |
|---|---|
| Routable range | A /26 from `10.0.0.0/8`, `172.16.0.0/12` or `192.168.0.0/16` that no network behind your Transit Gateway uses ([Check the ranges are free](#check-the-ranges-are-free)). A larger range is accepted: `init` takes its first /26 and prints it, and that /26 is what your network team routes. A range outside the three private blocks is refused: such a site uses one range. |
| Routable subnets, load balancer addresses, NAT addresses | Press Enter. Three /28 subnets, one per availability zone, in the /26; the load balancer takes host 4 of each and the NAT gateway host 5. The summary prints the six addresses: your firewall rules and DNS records (Step 5.1) need them before anything is built. |
| Internal range | Press Enter for `100.64.0.0/16`. It is never a private range (the private blocks are your network's) and is never announced to your network. |
| Node, endpoint and bastion subnets | Press Enter: the defaults for the internal range. |
| Transit Gateway id | `tgw-...`: a gateway owned by a **different AWS account** than the site, shared with the site's account through AWS Resource Access Manager and accepted there. A gateway the site's own account owns is refused at plan, and so is one that is not shared yet. |
| Ranges allowed to reach the load balancer | Your users' networks, your administrators', the CTERA Portal's servers and the networks the people running `cteraops` connect from. Required. Each one is also a route back to the Transit Gateway, so replies need nothing more. A range equal to or inside the routable /26 is refused: a range that contains it is accepted. |
| Ranges pods may start connections to | Press Enter for the whole private block the /26 is in (`10.0.0.0/8` for a /26 in `10.x`): Portals and DirectIO hosts added per tenant, long after the build, are then reachable with no change. Add the range of any identity provider, AI service, Portal or DirectIO host **outside** that block. Anything not listed has no route out. Narrow the list only when your security rules require it, and then list every host the platform must call; each addition is a build change. Hosts inside `10.100.0.0/16` or `172.20.0.0/16` may be unreachable: the cluster keeps one of the two for its own services. |
| Route to your identity provider; route to the AI endpoint | `none` or `route/customer`. `route/customer` is the route through the NAT gateways and your Transit Gateway. With an identity provider, `init` also asks whether its public ranges join the NAT routes: `none` (the identity provider is inside the ranges above), `entra` (Microsoft Entra's shipped sign-in ranges) or `list` (you give the ranges). |
| Claude on Amazon Bedrock | Not asked on a dual-network site. With Bedrock, answer the AI endpoint route as above, then after `init` run `cteraops configure-tf --bedrock --yes` from the site folder: it writes `bedrock = true` and the inference profiles into both copies of `terraform.tfvars`. |

**Your firewall and DNS do not wait for the build.** As soon as the summary
has printed the addresses, your firewall admits inbound TCP 443 from the
allowed ranges to the three load balancer addresses, and outbound TCP 443
from the three NAT addresses to the identity provider, every Portal and
DirectIO host and the AI service; DNS gets the records of Step 5.1.

##### Check the ranges are free

The routable /26 and the ranges you allow in must not overlap anything your
Transit Gateway already carries. AWS shows the cloud side; your network team
confirms the rest. Run the first two commands in **every account that
attaches a VPC to the gateway** and the last two in the **gateway owner's
account**:

```
aws ec2 describe-vpcs --query "Vpcs[].CidrBlockAssociationSet[].CidrBlock" --output text
aws ec2 describe-route-tables --query "RouteTables[].Routes[].DestinationCidrBlock" --output text
aws ec2 describe-transit-gateway-route-tables --filters Name=transit-gateway-id,Values=<tgw id> --query "TransitGatewayRouteTables[].TransitGatewayRouteTableId" --output text
aws ec2 search-transit-gateway-routes --transit-gateway-route-table-id <route table id> --filters Name=type,Values=static,propagated --query "Routes[].[DestinationCidrBlock,State]" --output text
```

The /26 is free when none of the ranges the commands print contains it or
lies inside it, and your network team confirms that no on-premises range
does either. Another site's routable range on the same gateway is the
usual clash. The internal range never leaves the VPC, so it needs no such
check against your network; `init` refuses an internal range that overlaps
the routable range, an allowed ingress range or a NAT route (other than
`0.0.0.0/0`).

### Step 3.3 — Read the answers back

**Who:** the installer, in the Operator console.

Open `terraform.tfvars` and check every answer before Terraform:

- `lb_ingress_cidrs` lists **all** your allowed ranges, the VPN pool and the
  Portal included.
- `idp_nat_subnet_cidr` is inside your VPC range.
- `vpc_cidr`, `node_subnet_cidrs`, `endpoint_subnet_cidr` and
  `bastion_subnet_cidr` appear only when you answered something other than
  the defaults. With no such line, Terraform uses the default.
- A node size you typed appears as `<group>_instance_type`. A group with no
  line gets the default size.
- A dual-network site: `network_layout = "dual"`, `routable_cidr` (the /26
  your network team routes), `internal_cidr`, `transit_gateway_id`,
  `lb_private_ips` and `nat_private_ips` (the six addresses of the summary),
  `nat_route_cidrs` and `lb_ingress_cidrs`. There is no `vpc_cidr` line.

To change an answer, run `cteraops configure-tf` from the site folder. The
values it offers in brackets are **your earlier answers**, not built-in
defaults: press Enter to keep one. It rewrites the files and copies them
into `terraform/`.

**An account that holds another platform site: give this site its own
project tag.** The provisioner role recognizes the site's resources by the
tag `project` (P-06, A.8 in [prereqs-managed-aws.md](prereqs-managed-aws.md)).
Its default, `ctera-platform`, is the same for every site, and two sites
with the same value can act on each other's resources. `init` does not ask
for it. List the project tags the account's sites already use:

```
aws iam list-roles --query "Roles[?ends_with(RoleName,'-platform-provisioner')].RoleName" --output text
```

For each role it prints, `aws iam list-role-tags --role-name <role> --query "Tags[?Key=='project'].Value" --output text`
shows its tag. When any role is listed, add a `tags` block with a value no
other site uses to **both** copies of `terraform.tfvars`, before the first
apply. Windows, from the site folder:

```powershell
$Tags = "`ntags = {`n  project = `"<prefix>-platform`"`n}`n"
Add-Content -Path terraform.tfvars, terraform\terraform.tfvars -Value $Tags -Encoding ascii
```

macOS and Linux:

```bash
printf '\ntags = {\n  project = "<prefix>-platform"\n}\n' | tee -a terraform.tfvars terraform/terraform.tfvars
```

Never in a `.auto.tfvars` file (Step 4.1): the first apply does not read
it. After any later `cteraops configure-tf`, check that the block is still
in both copies.

**Check:** `terraform.tfvars` and `terraform/terraform.tfvars` are the same
and hold what you intend. (`check-account` compares the two and fails when
they differ: one was edited by hand, and Terraform reads only the copy in
`terraform/`.)

### Step 3.4 — Check the account

**Who:** the installer, in the Operator console.

Before anything is built, ask the account whether it can hold the site.
Read-only; nothing is created or changed. From the site folder:

```
cteraops check-account
```

It prints one row per check, each PASS, WARN, FAIL or INFO:

- your sign-in is in the site's account and partition;
- the region's three availability zones offer every instance type;
- the region offers every private endpoint the network needs;
- EKS offers the Kubernetes version;
- the vCPU quota covers the site at install (FAIL) and at full growth
  (WARN);
- the two EKS service-linked roles (INFO when absent: the build creates
  them);
- **each of the three tier roles can be assumed with your sign-in, and holds
  the whole access policy** (the cluster and host access, the load-balancing
  reads, the bundle store). For a role that lacks it, `check-account` writes
  `tier-access-<tiers>.json` for **your partition** and prints the exact
  `aws iam put-role-policy` command that attaches it;
- once `bootstrap-provisioner` has run, **the provisioner role's rights
  against what this site's apply needs** (a role created from an older
  release lacks some: re-apply `bootstrap-provisioner` with admin
  credentials);
- the identity provider's issuer has the form the platform reads (an Okta
  organization address fails here);
- the AI route, and with Bedrock the model access of the inference profiles;
- the two `terraform.tfvars` copies agree.

**Check:** the last line says `check-account: ready`. Every FAIL row says
what to change: another region (`cteraops configure-tf`, then this step
again), a quota increase in the Service Quotas console, your sign-in added
to a tier role's trust policy, or the written policy attached. A role that
"cannot be assumed" right after it was created usually needs a minute.

An Operator sign-in without `iam:SimulatePrincipalPolicy` gets a WARN on
the tier role rows (`your sign-in cannot simulate its policy`) and the
bundle store access is not tested before `up` (Step 1.4, last paragraph).

Run this step again on the install day, right before Step 6.1: access to a
tier role can be time-limited, and `up` meets a refused role only when it
first needs it, up to two hours in.

---

## Part 4 — Build the infrastructure with Terraform

### Step 4.1 — Check the site's network ranges

**Who:** the installer and your network team, before any apply.

The ranges come from your answers in Step 3.2. When you kept the defaults of
a built network, `terraform.tfvars` holds no line for them and Terraform
uses:

| Input | Default |
|---|---|
| `vpc_cidr` | `10.100.0.0/16` |
| `node_subnet_cidrs` | `10.100.0.0/22`, `10.100.4.0/22`, `10.100.8.0/22` |
| `endpoint_subnet_cidr` | `10.100.12.0/24` |
| `bastion_subnet_cidr` | `10.100.13.0/24` |

A dual-network site has no such defaults: `terraform.tfvars` always holds
the routable range, the internal range and every subnet (Step 3.3), and
`cteraops configure-tf` refuses a `terraform/*.auto.tfvars` file that sets
any of them.

To change a range, run `cteraops configure-tf` (Step 3.3). All the ranges
move together: the subnets and the NAT subnet lie inside the VPC range and
do not overlap. `init` checks this when you answer, and `terraform plan`
refuses a subnet or a NAT subnet outside the VPC range and names the value
to change. Decide the VPC range before the apply and treat it as fixed
afterwards.

Do not keep the ranges in a variables file of your own. A
`terraform/*.auto.tfvars` file that sets one of them overrides
`terraform.tfvars`; `cteraops configure-tf` prints a `WARNING` that names
such a file. Do **not** set `tags` in such a file either: the first apply
in Step 4.2 does not read it, and the later applies are then refused.

**Check:** the ranges Terraform will use (the lines in `terraform.tfvars`,
or the defaults above) are the ones your network team gave you, and no
`WARNING` named an `.auto.tfvars` file.

### Step 4.2 — Three applies, in this order

**Who:** the Privileged console (the first apply), the Provisioner console (the second and third), then the Operator console (`check-account`).

A new account needs three applies. All three read the same
`terraform.tfvars`. In PowerShell, keep the quotes around every
`-flag=value` argument.

- Always pass `-var-file` in the first two applies exactly as shown.
  Without it Terraform uses its own defaults and builds the role and the
  bucket under the wrong name.
- If an apply fails with `AccessDenied` or "not authorized", do not grant
  anything by hand. The provisioner role's rights are narrow on purpose:
  send the full error text to CTERA. One exception: the second apply
  failing that way right after the first usually means the new role is not
  in effect yet. Wait a minute and run it again.
- The first two applies keep their Terraform state in files in the site
  folder (`terraform/bootstrap-provisioner/terraform.tfstate` and
  `terraform/bootstrap-state/terraform.tfstate`). Those files exist nowhere
  else. After the third apply, copy them to a safe place outside the
  laptop, together with `terraform.tfvars`, `backend.hcl`, `cteraops.yaml`,
  and `customer-config.yaml`. Never copy a file that holds secrets.

**An account that held a site with this prefix before.** Taking a site
down removes what the third apply built and keeps the provisioner role,
the five policies of the first apply and the state bucket, so a later install of the same
prefix finds them. Look before the first apply:

```
aws iam get-role --role-name <prefix>-platform-provisioner --query Role.Arn --output text
aws s3api head-bucket --bucket <prefix>-platform-tfstate-<account>
aws secretsmanager list-secrets --query "SecretList[?starts_with(Name,'<prefix>-platform/')].Name" --output text
```

`NoSuchEntity`, `Not Found` and an empty list mean nothing is left: go on
with the first apply. Otherwise:

- **The role and the bucket.** If you kept the two state files of the
  earlier install (the copy this step asks for), put them back as
  `terraform/bootstrap-provisioner/terraform.tfstate` and
  `terraform/bootstrap-state/terraform.tfstate`: the first two applies then
  update what exists. Without them the applies fail with `EntityAlreadyExists`
  and `BucketAlreadyOwnedByYou`: delete what is left instead, with admin
  credentials (the role, its three attached policies, its boundary and the
  workload boundary), and the applies create it again. **This cannot be
  undone:** the bucket's every version goes with it. **TO CONFIRM** with
  the rehearsal: these blocks have not run on an account. Windows:

  ```powershell
  $Prefix    = "<prefix>"
  $Account   = aws sts get-caller-identity --query Account --output text
  $Partition = (aws sts get-caller-identity --query Arn --output text).Split(":")[1]
  $Role = "$Prefix-platform-provisioner"; $Iam = "arn:${Partition}:iam::${Account}"
  foreach ($p in "infra","delegation","iam") { aws iam detach-role-policy --role-name $Role --policy-arn "$Iam`:policy/$Role-$p" }
  aws iam delete-role-permissions-boundary --role-name $Role
  aws iam delete-role --role-name $Role
  $Policies = @("infra","delegation","iam","boundary" | ForEach-Object { "$Iam`:policy/$Role-$_" }) + "$Iam`:policy/$Prefix-platform-workload-boundary"
  foreach ($arn in $Policies) {
    foreach ($v in (aws iam list-policy-versions --policy-arn $arn --query "Versions[?!IsDefaultVersion].VersionId" --output text) -split "\s+" | Where-Object { $_ }) { aws iam delete-policy-version --policy-arn $arn --version-id $v }
    aws iam delete-policy --policy-arn $arn
  }
  $Bucket = "$Prefix-platform-tfstate-$Account"
  $v = aws s3api list-object-versions --bucket $Bucket --output json | ConvertFrom-Json
  $items = @($v.Versions) + @($v.DeleteMarkers) | Where-Object { $_ } | ForEach-Object { @{ Key = $_.Key; VersionId = $_.VersionId } }
  if ($items) { [IO.File]::WriteAllText("$env:TEMP\tfstate-delete.json", (@{ Objects = @($items); Quiet = $true } | ConvertTo-Json -Depth 4 -Compress)); aws s3api delete-objects --bucket $Bucket --delete "file://$env:TEMP\tfstate-delete.json" }
  aws s3api delete-bucket --bucket $Bucket
  ```

  macOS and Linux:

  ```bash
  PREFIX="<prefix>"
  ACCOUNT=$(aws sts get-caller-identity --query Account --output text)
  PARTITION=$(aws sts get-caller-identity --query Arn --output text | cut -d: -f2)
  ROLE="$PREFIX-platform-provisioner" IAM="arn:$PARTITION:iam::$ACCOUNT"
  for p in infra delegation iam; do aws iam detach-role-policy --role-name "$ROLE" --policy-arn "$IAM:policy/$ROLE-$p"; done
  aws iam delete-role-permissions-boundary --role-name "$ROLE"
  aws iam delete-role --role-name "$ROLE"
  for arn in "$IAM:policy/$ROLE-infra" "$IAM:policy/$ROLE-delegation" "$IAM:policy/$ROLE-iam" "$IAM:policy/$ROLE-boundary" "$IAM:policy/$PREFIX-platform-workload-boundary"; do
    for v in $(aws iam list-policy-versions --policy-arn "$arn" --query 'Versions[?!IsDefaultVersion].VersionId' --output text); do aws iam delete-policy-version --policy-arn "$arn" --version-id "$v"; done
    aws iam delete-policy --policy-arn "$arn"
  done
  BUCKET="$PREFIX-platform-tfstate-$ACCOUNT"
  aws s3api list-object-versions --bucket $BUCKET --output json --query '{Objects: [Versions[], DeleteMarkers[]][][].{Key: Key, VersionId: VersionId}, Quiet: `true`}' > /tmp/tfstate-delete.json
  grep -q '"Key"' /tmp/tfstate-delete.json && aws s3api delete-objects --bucket $BUCKET --delete file:///tmp/tfstate-delete.json
  aws s3api delete-bucket --bucket $BUCKET
  ```

  A bucket with more than 1,000 versions needs the delete step run until
  the list is empty.
- **Secrets under `<prefix>-platform/`.** `up` never asks again for a secret
  the secret manager already holds and never overwrites it (Step 5.3), so
  an earlier install's AI key or gateway certificate would be used as it
  is. Delete each one you will not reuse (it frees the name at once):
  `aws secretsmanager delete-secret --secret-id <name> --force-delete-without-recovery`.
- **The tier roles** (Step 1.4) stay as they are and serve the new install;
  check their trust policy still names the people who run it.

**Before the first apply (Operator console).** `init` made the `terraform`
folder. Give it to the Privileged console and to the Provisioner console
(the same folder when they share a disk):

```powershell
Compress-Archive terraform terraform.zip
```

```bash
zip -r terraform.zip terraform
```

**TO CONFIRM** with the rehearsal: `trust.auto.tfvars` for a Provisioner
console that is not the Privileged one.

**1. The provisioner role (Privileged console, once).** It creates the
role `<prefix>-platform-provisioner`, which every later apply runs as. Its
rights are the policy files in `terraform/bootstrap-provisioner`; review
them there. In the folder that holds the `terraform` folder, name the
Provisioner console's identity line (Step 1.4), then apply.

Windows (PowerShell):

```powershell
$Provisioner = "arn:aws-us-gov:iam::123456789012:role/TerraformRole"
"assume_principal_arns = [`"$Provisioner`"]" | Set-Content terraform\bootstrap-provisioner\trust.auto.tfvars -Encoding ascii
cd terraform\bootstrap-provisioner
terraform init
terraform apply "-var-file=../terraform.tfvars"
```

macOS and Linux (bash):

```bash
PROVISIONER="arn:aws-us-gov:iam::123456789012:role/TerraformRole"
printf 'assume_principal_arns = ["%s"]\n' "$PROVISIONER" > terraform/bootstrap-provisioner/trust.auto.tfvars
cd terraform/bootstrap-provisioner
terraform init
terraform apply "-var-file=../terraform.tfvars"
```

`$Provisioner` (`PROVISIONER`) is the identity line the Provisioner console
printed; replace only the text between the quotes. Use the ARN of an IAM
role, not of a signed-in session. When this console also runs the next two
applies, skip the first two lines: the role then trusts only the sign-in
that ran this apply.

**Check:** `Apply complete!`. If it stops with `These credentials belong to
account ...`, this console is signed in to another account than the one
`init` was answered for.

Keep `terraform/bootstrap-provisioner/terraform.tfstate` and
`trust.auto.tfvars`: they exist nowhere else, and applying this root again
needs both. Give a copy of both to the Operator, who keeps the site's
files.

**2. The state bucket (Provisioner console, once).** From the same
`terraform` folder, with this console's own sign-in: `terraform.tfvars`
names the role, and Terraform assumes it itself. Do not assume the role in
your shell first.

```
cd terraform/bootstrap-state
terraform init
terraform apply "-var-file=../terraform.tfvars"
```

**3. The site (Provisioner console).**

```
cd ..
terraform init "-backend-config=backend.hcl"
terraform plan -out site.plan
terraform apply site.plan
```

Read the plan before applying. The apply takes 30 to 40 minutes.

**Check:** the third apply ends with `Apply complete`, and
`terraform output lb_dns_name` prints the load balancer's name. On a
dual-network site the apply also leaves the output `transit_gateway_next_step`:
that is expected, and Step 4.3 comes next.

Keep `terraform/bootstrap-state/terraform.tfstate`, and give the Operator a
copy and the load balancer's name.

**Then (Operator console):** `cteraops check-account`. The `provisioner
role` row and the tier role rows are PASS. The `provisioner role` row is
PASS only when the Operator's sign-in holds `iam:GetRole` on the
provisioner role and `iam:SimulatePrincipalPolicy`; without them it is a
WARN (`cannot judge it`). On platform release 1.0.12 the
`tier role access` rows of a hardened policy are FAIL here: a known false
FAIL that does not block the install (Troubleshooting).

**Who to go back to** when something changes after the build:

| What changed | Go back to |
|---|---|
| An answer (`cteraops configure-tf`) | The Operator console writes the files; the Provisioner console gets the new `terraform.tfvars` and applies |
| The region, a route to or from `route/nat`, the exposure to or from `nlb`, the network layout between one range and two, a new release of the Terraform, or `check-account` says the provisioner role's rights are older than this release | The Privileged console: the first apply again, with the state file and `trust.auto.tfvars` it kept |
| A new person runs `cteraops` | The Privileged console: add their identity line to the trust policy of the three tier roles |
| A new person runs Terraform | The Privileged console: add their identity line to `trust.auto.tfvars`, then the first apply again |

### Step 4.3 — A dual-network site: accept the attachment and apply again

**Who:** the Transit Gateway's owner, in the gateway's own AWS account (accept, route), then the Provisioner console (the apply).

Skip this step on a site with one range and on a
VPC you bring.

AWS refuses a route to a Transit Gateway until the VPC's attachment is
accepted, so the third apply builds everything except the routes to the
gateway. It ends with `Apply complete` and the output
`transit_gateway_next_step`, which names the waiting attachment:

```
cd terraform
terraform output transit_gateway_next_step
```

Send that text to the owner of the Transit Gateway. Their part is done in
the gateway's account; Terraform never does it and the provisioner role
holds no right on the gateway, its route tables, associations or
propagations:

1. Accept the attachment, unless the gateway accepts shared attachments by
   itself (the build still needs the second apply then).
2. Associate the attachment with the gateway route table that leads to your
   network (a gateway with default association does this by itself), and
   **keep route propagation off** for it.
3. Add one static route for the routable /26 to the attachment, in the route
   table your network's attachments use.
4. Check that the route table the site's attachment is associated with leads
   to the ranges of Step 3.2: the ranges allowed in and the ranges pods may
   reach. On a gateway that already serves your network it does.

The owner's commands, in the gateway's account and region. Fill in the
attachment id from `transit_gateway_next_step`, the route table id
(`aws ec2 describe-transit-gateway-route-tables --filters Name=transit-gateway-id,Values=<tgw id> --query "TransitGatewayRouteTables[].[TransitGatewayRouteTableId,DefaultAssociationRouteTable]" --output text`
lists them) and the routable /26. Each line runs as it is in PowerShell
and in bash:

```
aws ec2 accept-transit-gateway-vpc-attachment --transit-gateway-attachment-id <attachment id>
aws ec2 describe-transit-gateway-vpc-attachments --transit-gateway-attachment-ids <attachment id> --query "TransitGatewayVpcAttachments[0].State" --output text
aws ec2 get-transit-gateway-route-table-associations --transit-gateway-route-table-id <route table id> --query "Associations[?TransitGatewayAttachmentId=='<attachment id>'].State" --output text
aws ec2 get-transit-gateway-route-table-propagations --transit-gateway-route-table-id <route table id> --query "TransitGatewayRouteTablePropagations[?TransitGatewayAttachmentId=='<attachment id>'].State" --output text
aws ec2 create-transit-gateway-route --transit-gateway-route-table-id <route table id> --destination-cidr-block <routable /26> --transit-gateway-attachment-id <attachment id>
aws ec2 search-transit-gateway-routes --transit-gateway-route-table-id <route table id> --filters Name=type,Values=static --query "Routes[].[DestinationCidrBlock,State,TransitGatewayAttachments[0].ResourceType]" --output table
```

- The second line prints `available` once the acceptance is done (a
  minute or two; `pendingAcceptance` or `pending` before that).
- The third prints `associated`. Empty: the gateway does not associate by
  itself; run `aws ec2 associate-transit-gateway-route-table --transit-gateway-route-table-id <route table id> --transit-gateway-attachment-id <attachment id>`.
- The fourth prints nothing. `enabled`: run `aws ec2 disable-transit-gateway-route-table-propagation --transit-gateway-route-table-id <route table id> --transit-gateway-attachment-id <attachment id>`.
- The last lists the /26 with the type `vpc`, state `active`, next to the
  routes toward your networks (row 0.12 of Part 0).

Then apply again, from the same folder and with the same sign-in:

```
terraform plan -out site.plan
terraform apply site.plan
```

The second apply finds the accepted attachment, adds the routes to the
gateway in the routable route table and changes nothing else.

**Check:** the second apply ends with `Apply complete` and no longer prints
`transit_gateway_next_step`. Do not run `cteraops up` before this: until
the routes exist, the cluster does not reach the identity provider or the
AI endpoint and the hostnames do not answer, and the checks
`node-idp-egress` and `dns-records` fail on exactly that.

---

## Part 5 — Connect the site

Steps 5.1 to 5.3 come before the first `cteraops up`.

### Step 5.1 — DNS

**Who:** the owner of the DNS zone.

The site has two host names: the user host (for example
`ctera.<your domain>`) and the admin host (for example
`ctera-admin.<your domain>`). You answered them in `init`, they are in
`customer-config.yaml`, and they cannot be changed after the install. The
certificate you give the site must name both. Create both records in the
DNS your users and your laptop resolve. The names are the **only** two the
platform has: do not create a third.

**A dual-network site uses addresses, not the load balancer's name.** The
load balancer's own name is a public AWS name your network may not resolve.
Create, for **each** of the two host names, **one `A` record per load
balancer address**: three records each, at the addresses `init` printed
(`lb_private_ips` in `terraform.tfvars`). No alias and no CNAME. The
addresses are fixed when `init` is answered, so these records do not wait
for the build. The two numbered steps below are for a site with one range
and for a VPC you bring.

With Route 53, in the zone's own account. First list what already exists
for the two names (an earlier install leaves an alias to a load balancer
that no longer exists):

```
aws route53 list-resource-record-sets --hosted-zone-id <zone id> --query "ResourceRecordSets[?Name=='<user host>.' || Name=='<admin host>.']"
```

Remove any record it prints for those names (in the Route 53 console:
select it, **Delete record**). Then save this as `site-dns.json`, with the
three addresses of `lb_private_ips`:

```json
{"Changes":[
 {"Action":"UPSERT","ResourceRecordSet":{"Name":"<user host>","Type":"A","TTL":60,"ResourceRecords":[{"Value":"<address 1>"},{"Value":"<address 2>"},{"Value":"<address 3>"}]}},
 {"Action":"UPSERT","ResourceRecordSet":{"Name":"<admin host>","Type":"A","TTL":60,"ResourceRecords":[{"Value":"<address 1>"},{"Value":"<address 2>"},{"Value":"<address 3>"}]}}
]}
```

and apply it:

```
aws route53 change-resource-record-sets --hosted-zone-id <zone id> --change-batch file://site-dns.json
```

A public zone answering private addresses is normal for this site; your
network's resolver must pass such answers through (some resolvers drop
private answers from public zones as a rebinding protection).

1. Read the load balancer's DNS name, in the `terraform` folder:

```
terraform output lb_dns_name
```

2. Create two records, one per host name. Use an alias or a CNAME to that
   name, not a copy of its addresses. The load balancer is internal, so the
   names resolve to private addresses.
   - **Route 53 in the load balancer's account:** an `A` record with an alias
     to the load balancer. The alias takes the load balancer's hosted zone id
     from `aws elbv2 describe-load-balancers --names <prefix>-platform-nlb
     --query "LoadBalancers[0].CanonicalHostedZoneId"`.
   - **Route 53 in another account, or any other DNS:** a `CNAME` from each
     host name to the `lb_dns_name` value.
   - **Whoever owns the zone** creates the records. Changing records usually
     needs credentials for the zone's own account, not the account the site
     runs in. Ask early.

The load balancer's DNS name changes whenever Terraform replaces the load
balancer. A record that still names the old
one resolves to nothing, so update both records after any apply that
replaces it.

**Check:** from the laptop, `nslookup <user host>` and
`nslookup <admin host>` both return addresses inside your VPC
range (on a dual-network site, the three load balancer addresses in the
routable /26). An answer of `127.0.0.1` means a leftover line in the laptop's hosts
file: remove it (`cteraops doctor` finds it).

### Step 5.2 — Reach the site from the laptop

**Who:** your network team (routes, firewall); the installer checks it from the Operator console.

The laptop needs a route to the load balancer (your network or a VPN), and
the range the laptop's traffic **arrives from** must be one of the allowed
ranges you gave `init`. Behind a VPN that translates addresses, that is the
VPN's address, not the laptop's own. `cteraops login` prints a sign-in
address on the admin host, and a browser must be able to open it.

On a dual-network site the route is your network and the Transit Gateway
(Step 4.3 builds its last part), and your firewall admits TCP 443 from the
laptop's range to the three load balancer addresses.

Port 443 to the admin host is the test. `cteraops verify-admin` says what
the silence is: a **timeout** means packets are dropped (the load balancer's
security group does not admit your range, or there is no route); a
**refusal** means the address answered and nothing accepts (the listener or
its targets).

**Check:** the laptop's range is in `lb_ingress_cidrs` in
`terraform.tfvars`, and `cteraops verify-admin` is not needed yet: you run
it in Step 6.3.

### Step 5.3 — The certificate, `customer-config.yaml` and the secrets

**Who:** the installer, in the Operator console.

**The certificate.** Step 1.3 prepared it, days ahead
([certificates.md](certificates.md)). To prepare it again from the site
folder (a renewed certificate, or a check now that the site has its host
names), with whatever the authority sent (a zip, a folder, loose files, a
`.pfx`):

```
cteraops cert prepare --from <the zip, folder or files> --key <key.pem when it is not among them>
```

It builds two files in `cert-prepared/`: `tls.crt` (the leaf first, then
every intermediate, which the gateway serves) and `ca-bundle.pem` (the
self-signed **root**, which is `sso.caBundle`). It checks what the install
checks: the key matches the leaf, the chain is complete, the names include
both host names (a wildcard certificate for the domain is accepted), the
dates are valid, and the root anchors the chain. A problem is a FAIL with
the fix; nothing is installed. `up` runs the same gate and stops on a FAIL
**before** it downloads anything.

**`customer-config.yaml`** holds your own answers. `up` reads it once, when
it sets up the cluster; the cluster then keeps its own copy. Read it before
`up`; it looks like this. To change an answer, edit the file; if it changed
after the first delivery, `up` notices and re-enters at `bundle` (Part 9).
Settings `init` does not ask about (extra sign-in users, session lifetimes,
a proxy to the identity provider) are added by hand.

```yaml
customer: <your organization's short name>
version: "1"

registry:
  repoPrefix: ctera

secretStore:
  kind: SecretStore
  name: customer-store
  namespace: ctera-system
  provider:
    aws:
      service: SecretsManager
      auth:
        jwt:
          serviceAccountRef:
            name: ctera-eso

network:
  adminHost: ctera-admin.<your domain>
  userHost: ctera.<your domain>

ai:
  endpoint: https://<your AI endpoint>

sso:
  roleMappings:
    platform-admin:
      groups: [platform-admin]
      users: [<admin email>]
    platform-viewer:
      groups: [platform-viewer]
      users: []
  breakGlass:
    enabled: true
  gatewayCert: customer
  caBundle: |
    -----BEGIN CERTIFICATE-----
    <the root from cert-prepared/ca-bundle.pem>
    -----END CERTIFICATE-----
  connector:
    type: oidc
    issuer: https://login.microsoftonline.com/<your directory id>/v2.0
    clientID: "<the sign-in application's client id>"
    claims:
      email: preferred_username
      groups: roles
      emailVerified: none
```

| Setting | What you set |
|---|---|
| `registry`, `secretStore` | Copy as shown |
| `network.adminHost`, `network.userHost` | The two host names from Step 5.1: two different names, no `https://`, no port. **They cannot be changed after the install.** |
| `ai.endpoint` | Your AI endpoint. Leave the block out only when the site's AI is Bedrock or the route to the AI endpoint is `none`. |
| `sso.roleMappings` | Who is a platform admin or viewer. `groups` are the values your identity provider sends (with Microsoft Entra, the application roles); `platform-admin` must not be empty. |
| `sso.gatewayCert` | `customer` when you supply your own certificate in the intake; leave the line out to use a certificate the platform issues |
| `sso.caBundle` | **Required with `gatewayCert: customer`**, public authority or private: the self-signed root of the chain, `cert-prepared/ca-bundle.pem`. Without it the platform's own components cannot trust the gateway's certificate and Dashboards, the workflows server and the gateway gate fail. |
| `sso.connector` | Your identity provider. Leave the block out when the route to the identity provider is `none`; the site then signs in with its own password database, and `cteraops sso apply` adds the identity provider later ([Step 6.5](#step-65--add-the-identity-provider-later)). |
| `contentServices.signIn` | Add it only when the site runs Content Services tenants: the issuer of the identity provider those users sign in with |

Do not put anything the infrastructure decides in this file (region,
account, role ARNs, registry host, ranges). `up` takes those from the
installation host and refuses a file that carries them.

**The secrets** do not have to be written in any file, on the laptop or on
the installation host. `cteraops up` asks for them when it starts
(Step 6.1), holds them in memory only, and hands them to the site, which
stores them in your AWS Secrets Manager. This is the recommended way. Have
these at hand:

| Secret | Asked when | How you answer |
|---|---|---|
| The sign-in application's client secret | `customer-config.yaml` has `sso.connector` | Paste it; nothing is shown |
| The TLS certificate | `sso.gatewayCert` is `customer` | The path of `cert-prepared/tls.crt` (recommended), or paste the PEM and end with an empty line. Leaf first, then the intermediates. |
| The certificate's private key | With the certificate | The path of its PEM file (recommended). Or paste the whole PEM, up to its `-----END` line. Nothing is shown, so paste once only: a second paste goes to the next question or to your shell, where the key is visible and stays in the shell's history. |
| The AI endpoint's API key | Every site that does not use only Bedrock | Paste it; nothing is shown |

A secret your secret manager already holds is not asked for and is never
overwritten: change a secret there (for the certificate,
[certificates.md](certificates.md#replace-the-gateway-certificate)).

A secrets file is optional. It is meant for a run with no terminal, which
cannot ask: put the secrets in a YAML file with the keys
`connectorClientSecret`, `tls.crt`, `tls.key` and `aiApiKey`, and name it
with `cteraops up --sensitive-intake-file <path>`. `up` reads a secrets file
only when this flag names it. The file may hold only some of the secrets:
`up` takes those from it and asks for the others. This is not recommended:
the secrets sit on disk in plain text. Never commit that file, and delete it
after the install.

**Check:** `cteraops cert prepare` ended with no FAIL, `customer-config.yaml`
is in the site folder with the host names from Step 5.1 and `sso.caBundle`
set, and you have every secret in the table that applies to your site.

---

## Part 6 — Install the platform

### Step 6.1 — First `cteraops up`

**Who:** the installer, in the Operator console.

Prepare first:

1. Refresh the AWS sign-in (`aws sso login`): the install runs for hours.
2. Run `cteraops check-account` again (Step 3.4).
3. Keep the laptop awake: sleep ends the connection to the installation
   host in the middle of a phase. Plug it in. Windows:
   `powercfg /change standby-timeout-ac 0` (`powercfg /change
   standby-timeout-ac 30` restores a 30-minute timeout afterwards). macOS:
   `caffeinate -dimsu &`. Linux: `systemd-inhibit --what=sleep sleep infinity &`.
4. Have the secrets of Step 5.3 at hand: `up` asks for them first, before
   it downloads anything (`== secrets: this install needs these, and the
   site does not hold them yet`). After that it needs no more answers. On a
   later run it first asks the site which secrets it already holds and does
   not ask for those (`... the site's secret manager holds it - not
   asked`). When the site cannot answer, it says so and asks for each.

`up` runs `cteraops doctor` first and checks the certificate before it
downloads anything: a FAIL in either stops the run in the first minute.

Then, from the site folder, with the release `init` used:

```
cteraops up --version <release>
```

The first line names the site (`site: <folder> (cloud=aws/public, ...)`).
Confirm it is yours.

It takes 1.5 to 2.5 hours. `up` uses all three tier roles: the admin role
from its first phase, the operator role for the download, and the ceremony
role from `site-key-push`. Your sign-in must be trusted by all three before
you start; a missing one stops `up` only when it is first needed.

| # | Phase | What happens |
|---|---|---|
| 1 | `prereqs` | Checks the laptop, the tools, your sign-in, and that you can assume the admin role |
| 2 | `provision-bastion` | Prepares the installation host and runs its 8 checks |
| 3 | `bundle` | Downloads the release (several GB) and copies it into the site; the installation host checks that it is signed by CTERA and made for this site (`[OK] platform release ...`) |
| 4 | `cteractl-bootstrap` | Readiness checks, then the base components. The longest phase. |
| 5 | `site-key-push` | Stores the site key in your secret manager (ceremony role) |
| 6 | `preflight-ceremony` | Proves the ceremony role's access |
| 7 | `preflight-platform` | Platform readiness checks |
| 8 | `push-artifacts` | Delivers the platform definition; the platform starts installing |
| 9 | `verify-platform` | Waits until every platform application is healthy, up to 35 minutes; an application whose last operation failed and is stuck is started again once |
| 10 | `site-key-confirm` | Needs your site sign-in: the first run stops here |
| 11 | `verify-admin` | Second run: opens the admin host in a headless browser |
| 12 | `seal` | Second run: the final rotation of the internal admin password |

During `bundle`, a first install prints a line that ends `- continuing
without it`. It is expected: the site does not exist yet.

The run **pauses at `site-key-confirm`** with:

```
-- site-key-confirm: waiting for your sign-in
The platform is installed and verified. To finish the install:
  1. cteraops login
  2. cteraops up
```

**That is the normal end of the first run**, not a failure. The command
returns exit code 3 for it, so a script can tell this pause (3) from a
failure (1).

**Check:** `verify-platform` printed its report with no failed row, and the
run ended with the block above.

A run that stops earlier resumes where it stopped: read the message, fix
what it names, and run the same command again. `cteraops status` lists
every phase as done or pending. When the stop is not obvious, run
`cteraops diagnose` (Part 9) and read its report before changing anything.
Never add `--reset` on a site you want to keep.

Run `cteraops login` and `cteraops tunnel` only **after** the first `up` has
reached `site-key-confirm`: before that the installation host has no cluster
to talk to (`kubectl: command not found`).

### Step 6.2 — Sign in, then `up` again

**Who:** the installer, in the Operator console and a browser.

```
cteraops login
```

`login` prints a sign-in address with the code already filled in, for
example `https://<admin host>/dex/device?user_code=XXXX-XXXX`, and waits
("login: waiting for you to finish in the browser..."). Leave it running.
Open the address in a browser, sign in with your identity provider, and
`login` finishes by itself.

A site without an identity provider signs in as `admin@ctera.local`. Read
that account's password first; the read is recorded in the cluster's audit
log by design:

```
cteraops break-glass get dex-admin-password
```

When Step 6.3 has passed, retire the password you read:
`cteraops break-glass rotate dex-admin-password`. The next sign-in reads the
new one the same way.

**Check:** `login` prints `CTERA release keys refreshed from the site` and
`this site runs platform release <release>; cteraops commands use its
cteraops from now on`, then returns to the prompt.

Then run `up` again. It finishes the site key setup, deletes the laptop's
copy of the key, opens the admin host in a headless browser
(`verify-admin`), and ends the install's privileged window (`seal`). This
run needs no `--version`: it downloads nothing.

```
cteraops up
```

**Check:** `seal` prints `Sealed.`, then `All phases complete.` and `up:
platform release <release> is installed; cteraops commands use its
cteraops`.

If you used a secrets file (Step 5.3), delete it from the laptop now. A
later change that re-runs the cluster setup (`cteraops up --from
cteractl-bootstrap`) does not ask again for a secret your secret manager
already holds. To change a secret, change it in your secret manager.

**If the admin host does not resolve yet** (the DNS records of Step 5.1 are
not there): the browser shows `ERR_NAME_NOT_RESOLVED` and `login` prints
`<admin host> does not point at the tunnel on this machine - add to your
hosts file: 127.0.0.1  <admin host>`. Create the records and run `login`
again. As a temporary measure only:

- Add `127.0.0.1  <admin host>` and `127.0.0.1  <user host>` to the hosts
  file from an administrator Command Prompt (Windows; then `ipconfig
  /flushdns`) or with `sudo` (macOS and Linux: `/etc/hosts`).
- Or, without administrator rights on Windows, start a separate browser
  that maps the name for itself only, and paste the sign-in address into it:

```cmd
"C:\Program Files\Google\Chrome\Application\chrome.exe" --user-data-dir=C:\site-login-profile --host-resolver-rules="MAP <admin host> 127.0.0.1" "<sign-in address>"
```

While the names point at `127.0.0.1`, the second `up` stops at
`verify-admin` (`fronting-lb-reencrypt  FAIL ... WinError 10061`). Run it
with `--tunnel`: `cteraops up --tunnel`. Remove the
hosts lines as soon as the DNS records exist.

### Step 6.3 — Verify the platform

**Who:** the installer, in the Operator console.

```
cteraops verify
```

`verify` checks the platform, the admin host (a headless browser, through
your network), the access model, and every tenant.

**Check:** the report ends with:

```
platform:     green
admin:        PASSED
access-model: PASSED
tenants:      green
```

The row `opensearch-data-sizing` states the size the data nodes were built
for; it is the size in `terraform.tfvars`, or the default.

- `admin: SKIPPED` means the browser check could not run on this laptop;
  the `verify-admin:` lines above it say why (Playwright missing:
  `cteraops doctor`).
- `admin: FAILED` on `dns-records` or `fronting-lb-reencrypt` means the
  laptop did not reach the site through its load balancer (Steps 5.1 and
  5.2); the row says whether the silence was a timeout or a refusal.
- One `NOT green` heals by itself: OpenSearch red with a shard whose reason
  reads `no_valid_shard_copy`. A data node was replaced, and the platform
  restores its data from the remote store within minutes. Wait 15 minutes
  and run `verify` again. Never restore anything by hand.

The full report is `.cteraops/verify-report.json`; send it when you ask CTERA
for help.

### Step 6.4 — Move to the real certificate

**Who:** the installer, in the Operator console. Writing the certificate to Secrets Manager (step 3) needs a sign-in that holds `secretsmanager:PutSecretValue` on the site's gateway secrets, usually the Privileged console.

Only for a site installed with a temporary certificate (Step 1.3), or any
move to a certificate with a **different root**. A renewal under the same
root is simpler ([certificates.md](certificates.md#replace-the-gateway-certificate)).
The site must trust the new root before it serves the new certificate, and
keep trusting the old root until then: `ca-bundle apply` refuses a CA set
that the certificate the site serves does not chain to.

**TO CONFIRM** with the rehearsal: this step has not run on a site yet.

1. Prepare the real certificate (Step 1.3) into a folder of its own:

   ```
   cteraops cert prepare --from <the files the authority sent> --key <key file> --host <admin host> --host <user host> --out cert-real
   ```

2. Trust both roots. In `customer-config.yaml`, set `sso.caBundle` to the
   temporary root **and** the new root (`cert-real/ca-bundle.pem`), one PEM
   block after the other. Change nothing else in the file. Then:

   ```
   cteraops ca-bundle plan
   cteraops ca-bundle apply
   ```

   `plan` shows the root added and what restarts. `apply` asks you to type
   `ca-bundle`, runs with the admin sign-in, and restarts, one at a time,
   the components that read the trust only at start. Its report lists any
   component to restart at a planned time (OpenSearch reads its trust in
   place and loads it only at start). **TO CONFIRM:** how to restart it.

3. Serve the new certificate. Write it to the site's Secrets Manager with
   your own AWS sign-in (the permission is in
   [certificates.md](certificates.md#replace-the-gateway-certificate)):

   ```
   aws secretsmanager put-secret-value --region <region> --secret-id <prefix>-platform/ctera-gateway-tls-crt --secret-string file://cert-real/tls.crt
   aws secretsmanager put-secret-value --region <region> --secret-id <prefix>-platform/ctera-gateway-tls-key --secret-string file://<key file>
   ```

   The gateway picks the pair up within an hour.

4. Check: `cteraops verify-admin` passes `gateway-tls-chain` and
   `gateway-trust-bundle`, a browser opens the admin host with no warning
   and shows the new certificate, and `cteraops login` succeeds.

5. Drop the temporary root. Set `sso.caBundle` to the new root only, then
   `cteraops ca-bundle plan` and `cteraops ca-bundle apply` again.

**Check:** `cteraops ca-bundle status` lists the new root only and says the
record and the site-trust ConfigMap agree; `cteraops verify` ends as in
Step 6.3. The CTERA Portal's Java runtime trusts the new root (Step 7.2).

### Step 6.5 — Add the identity provider later

For a site installed with password sign-in (identity-provider route
`none`). Run the parts in this order: the route first, because `cteraops
sso apply` refuses while the route is `none`, and the route replaces the
installation host, which is best done before the upgrade.

**1. The route (your infrastructure team).** From the site folder:

```
cteraops configure-tf --idp-egress route/customer
```

It asks the rest; the answers in brackets are the site's current ones:

| Question | Answer |
|---|---|
| Identity provider's public ranges (dual-network site) | `entra`: Microsoft Entra ID's sign-in ranges, shipped with the platform terraform. `list`: you give your identity provider's ranges. `none`: the identity provider is already inside the ranges pods may reach |
| Which Entra (with `entra`) | `public` (commercial Entra) or `usgovernment` (Entra Government, GCC High) |
| Your identity provider's ranges (with `list`) | Its published address ranges, comma-separated |

A site with one range answers `route/nat` instead, and re-applies
`bootstrap-provisioner` with admin credentials first (Step 4.2). The
command writes both copies of `terraform.tfvars`; then, in the site's
`terraform` folder:

```
terraform plan -out site.plan
terraform apply site.plan
```

The installation host is replaced (the route is one of its facts). Set up
the new one:

```
cteraops up --only provision-bastion
```

On your network: your firewall admits TCP 443 from the platform's three NAT
addresses to the identity provider, and on a dual-network site your network
carries the identity provider's public ranges onward from the Transit
Gateway and brings the replies back to the site's /26 (P-38).

**2. The platform release that reads the identity provider from the site.**
Skip this part when the site already runs it. A site without an identity
provider upgrades with nothing before it:

```
cteraops upgrade --version <the new release>
```

A site that already has an identity provider (you change or remove it in
part 3) first places it where the new release reads it, with the identity
provider unchanged (press Enter at each question), then upgrades:

```
cteraops sso apply --version <the new release>
cteraops upgrade --version <the new release>
```

Without that step the upgrade stops at the `site-sso-connector` check,
which names the same command.

**3. The identity provider.**

```
cteraops sso apply
```

It asks the questions `init` asks (Microsoft Entra ID or not, the issuer,
the client ID), writes them into `customer-config.yaml` (the previous file
stays as `customer-config.yaml.bak`), shows the plan, asks the client secret
(nothing is shown) and asks you to type `sso`. The secret is tested against
the identity provider from the cluster before anything changes; then the
sign-on service restarts with it. Your identity provider must send, as
groups, exactly the role group values answered at install (by default
`platform-admin` and `platform-viewer`). `apply` needs a terminal.

**Check:** `cteraops verify-admin`, a sign-in through the identity
provider, and a sign-in as `admin@ctera.local`.

`cteraops sso status` shows what the site runs and whether the sign-on
service's link to the connector's secret is as the platform wrote it;
`cteraops sso apply --remove` takes the identity provider out again (its
secret stays in the secret manager). A proxy route (`proxy`) cannot be
added after install: choose `route/customer` or `route/nat`.

---

## Part 7 — Create the first tenant

### Step 7.1 — Apply the tenant

**Who:** the installer, in the Operator console.

```
cteraops tenant apply --name <tenant> --latest --apps insightai --filesystem-elements <count>
```

A new tenant must name its applications with `--apps`: `insightai`,
`contentservices`, or both separated by a comma. `contentservices` also
needs `contentServices.signIn` in `customer-config.yaml` and the client id
of its sign-in application (`--cs-client-id`). `--latest` picks the newest
released tenant version.

`--filesystem-elements` is how many files and folders the tenant is
expected to hold: the number the customer gives for its sizing. It sets
the shard count of the tenant's file metadata index, the count CTERA's
SaaS gives a tenant of that size. A new tenant must name it when its
tenant release records the size. A tenant release that does not record
it refuses the flag: run the command without `--filesystem-elements`.

**A site built with Claude on Amazon Bedrock** (`init --bedrock` or
`configure-tf --bedrock`). The site offers Bedrock; the tenant's own file
chooses its models. A tenant file without model lists runs the default
models, which call the AI endpoint and need `ctera-ai-api-key`. When the
key was skipped at `up`, name Bedrock models in every list. After the
first apply, in the site folder:

```
cteraops tenant config get --name <tenant>
```

It writes `tenant-<tenant>.yaml`. Add this block at the end of the file
(the quotes are required):

```yaml
global:
  models:
    roles:
      chat.primary: ["bedrock/invoke/{geo}.anthropic.claude-sonnet-5-5", "bedrock/invoke/{geo}.anthropic.claude-haiku-5-5"]
      chat.fast: ["bedrock/invoke/{geo}.anthropic.claude-haiku-5-5"]
      chat.plan: ["bedrock/invoke/{geo}.anthropic.claude-sonnet-5-5", "bedrock/invoke/{geo}.anthropic.claude-haiku-5-5"]
```

Leave `{geo}` as written: the AI services fill it from the region (`us-gov`
in AWS GovCloud, `us` or `eu` elsewhere). The models must be among the
inference profiles the site was built with (Claude Sonnet 5.5 and Haiku 5.5
by default). Then apply the file:

```
cteraops tenant apply --name <tenant> --file tenant-<tenant>.yaml
```

The apply prints `AI key: not needed - every model list of tenant <tenant>
names bedrock/ models`. Without the block, the tenant's insight-ui,
agent-service and autonomous-reports-agent stay in
`CreateContainerConfigError` (`secret "...-ai-api-key" not found`).

A Content Services tenant also needs, before its first apply, the three
items of row 0.10: the cluster's path to the Portal and to each DirectIO
host (P-35), the tenant's own sign-in application (P-36), and from your
Portal administrator the Portal admin account and the DirectIO keys, and
the search settings after the apply (P-37, in [prereqs-managed-aws.md](prereqs-managed-aws.md)).

Before it starts, `tenant apply` says when the site's infrastructure
declares **no AI route** (no Bedrock, no AI endpoint door): the tenant
would start and its chat and reports could not answer. Decide then, not
after the customer's first question. `cteractl` also refuses a tenant
whose AI key is missing from the secret manager.

**Check:**

```
ALL GOOD - 1 applications Synced + Healthy
tenant <tenant>: PASS (<tenant>/tenant-verify-xxxxx)
```

A new tenant also prints `[WARN]` rows (indices not written yet, ingestion
schedules without a successful run, jobs with restarts). They are expected
while the tenant has no data; `PASS` is the result. Ingestion runs from an
**hourly** workflow: a first run of the schedule is not instant. Check
again later:

```
cteraops tenant verify --name <tenant>
```

### Step 7.2 — Connect the Portal

**Who:** the Portal administrator, on the Portal's network; the installer runs the `cteraops` commands in the Operator console.

`TO CONFIRM` on a real run of the Portal side.

**Trust in both directions.** The Portal and the platform call each other
over HTTPS, and each side accepts the other's certificate only when it
trusts the root that signed it. Settle both before the key pair:

1. The Portal trusts the platform's root. Give the Portal administrator
   `cert-prepared/ca-bundle.pem`, the root in `sso.caBundle`: the root only,
   never `tls.crt` and never the key. Unless it is a public CA, the Portal
   administrator installs it in the Portal's Java trust store
   ([portal-integration-aws.md](portal-integration-aws.md)). Give its
   SHA-256 fingerprint with it, so the administrator can confirm the file
   (`openssl x509 -in ca-bundle.pem -noout -fingerprint -sha256`).
2. The platform trusts the Portal's root. The platform's components read
   only their own CAs and `sso.caBundle`, never the system store, so the
   root that signed the Portal's certificate must be in `sso.caBundle`, a
   public CA included. From any machine that reaches the Portal, the issuer
   of the last certificate the Portal sends names that root:

   ```
   openssl s_client -connect <Portal address>:443 -servername <Portal host name> -showcerts </dev/null
   ```

   Get that root as a PEM file from the Portal administrator (or, for a
   public CA, from the authority's website) and confirm it anchors the
   Portal's chain; the output ends with `Verify return code: 0 (ok)`:

   ```
   openssl s_client -connect <Portal address>:443 -servername <Portal host name> -CAfile portal-root.pem </dev/null
   ```

   In `customer-config.yaml`, add it under `sso.caBundle` after the root
   already there (the platform's own root stays). Change nothing else in
   the file. Then:

   ```
   cteraops ca-bundle plan
   cteraops ca-bundle apply
   ```

   `plan` shows the Portal's root added, none removed, and what restarts.
   `apply` asks you to type `ca-bundle`, runs with the admin sign-in, and
   restarts, one at a time, the components that read the trust only at
   start.

   **Check:** `cteraops ca-bundle status` lists both roots and says the
   record and the site-trust ConfigMap agree.

Before the Portal admin enters anything, prove from the Portal's network
that the platform is reachable the way the Portal will use it. Run the
script on a Portal server (or any machine in the Portal's network); it
needs only the two host names and the CA bundle
([portal-integration-aws.md](portal-integration-aws.md)). The scripts are
`portal-side-check.sh` and `portal-side-check.ps1` in `customer-docs/scripts/`;
CTERA gives them to the Portal administrator:

```bash
./portal-side-check.sh <admin host> <user host> ca-bundle.pem
```

(Windows Portal servers: `pwsh .\portal-side-check.ps1 -AdminHost <admin host> -UserHost <user host> -CaBundle ca-bundle.pem`.)

Then, with the tenant ready and before Insight is configured in the
Portal, the Portal administrator runs the initial-load preflight as root on
**every** Portal server: each database server (the main and any replica)
and the server that runs Kafka Connect. It only reads. `<region>` is the
site's region (the tenant's bucket); `customer-docs/scripts/preflight-check.sh`:

```bash
sudo bash preflight-check.sh <user host>/<tenant> <region>
```

**Check:** every server ends with `READY`. Fix each `FAIL` line before the
key pair is entered; on the server that runs Kafka Connect the S3 line must
pass, or nothing reaches the tenant after the initial load
([portal-integration-aws.md](portal-integration-aws.md), section 4).

Then give the tenant's key pair to your Portal admin:

```
cteraops tenant portal-keys --name <tenant>
```

The Portal admin enters it in the Portal. Then, with the Portal's own
**portal id** (ask the Portal admin: the tenant shows a user only that
portal's documents, and with the wrong id the sign-in passes and no data
appears):

```
cteraops tenant verify-login --name <tenant> --portal-id <id>
```

**Check:** the command passes, and signing in through the Portal opens the
tenant.

---

## Part 8 — AWS GovCloud

What differs from a commercial account. Everything else in this document is
the same.

| Topic | GovCloud |
|---|---|
| Partition | ARNs start `arn:aws-us-gov:`. Every ARN you type or write in a policy carries it; `check-account` writes the tier policy for your partition. |
| Cloud environment | `usgovernment` in `init` |
| Instance sizes | The commercial default (`m7g`) is not offered in every GovCloud region; `init` proposes `m6g` and refuses a size the region does not offer, naming the nearest that is. |
| Endpoints | Services use the `.amazonaws.com` names in the GovCloud region; `check-account` lists any private endpoint the region lacks. |
| Bedrock | Model access is enabled twice, days ahead: first in the commercial account your GovCloud account is linked to, then on the Model access page of the Bedrock console in `us-gov-west-1`. The site role is in the `aws-us-gov` partition ([aws-govcloud-ai.md](aws-govcloud-ai.md)). |
| Sign-in | `aws sso login` for the GovCloud profile. A commercial profile in the same terminal is the most common cause of `NoCredentials` and `AccessDenied`: `cteraops doctor` shows the partition of the sign-in. |

---

## Part 9 — When a step fails

Start with `cteraops diagnose`. It reads, in one report, what a manual
session on the installation host would: the pods that are not running (with
the tail of their logs), the ArgoCD applications that are not Synced and
Healthy, the Argo workflows that failed (the gateway gate and the
self-checks) with their logs, the ExternalSecrets that are not Ready, the
certificate chain the gateway serves, and the recent warnings. Send
`diagnose-report.json` with the command that failed and its output.

| You are here | What to do |
|---|---|
| A run stopped before `seal` | Read the message, fix what it names, run the same command. It resumes at the stopped phase. `cteraops status` lists the phases. |
| You edited `customer-config.yaml` after the first delivery | Run `cteraops up`. It notices the file differs from what the `bundle` phase delivered and re-enters there; it says so. |
| `push-artifacts` says the certified tag exists with different content (an answer rendered into the release, `sso.caBundle`, changed) and the install is **not sealed** | Stop and call CTERA. Release tags cannot be changed; replacing one is a manual step CTERA performs on the site's Git service. |
| The gateway serves the wrong or an incomplete certificate | Run `cteraops cert prepare` on what you have; then, on an installed site, write it with `aws secretsmanager put-secret-value` to `<prefix>-platform/ctera-gateway-tls-crt` (and `-key` when the key changed) with your own sign-in, which needs `secretsmanager:PutSecretValue` on `<prefix>-platform/ctera-gateway-tls-*` ([certificates.md](certificates.md#replace-the-gateway-certificate)). The gateway picks it up within an hour. A new root: [Step 6.4](#step-64--move-to-the-real-certificate). |
| You added a CA to the CA bundle of an installed site (for example the Portal's) | `cteraops ca-bundle plan`, then `cteraops ca-bundle apply` (platform releases with site trust). A new root for the gateway certificate: [Step 6.4](#step-64--move-to-the-real-certificate). |
| You add, change or remove the identity provider of an installed site | [Step 6.5](#step-65--add-the-identity-provider-later), in its order: the route (`cteraops configure-tf`, the Terraform apply, `cteraops up --only provision-bastion`, your firewall), the release that reads the identity provider from the site (without an identity provider: `cteraops upgrade --version <new>` only; with one: `cteraops sso apply --version <new>` with it unchanged, then the upgrade), then `cteraops sso apply`. An upgrade refused by the `site-sso-connector` check: `cteraops sso apply --version <the release the upgrade brings>` with the identity provider unchanged, then the upgrade again. |
| `verify-platform` ends with an application whose last operation failed, and the cause is fixed | `verify-platform` starts that application's sync again, once, when it has been stuck for two polls. To do it yourself: `kubectl patch application <name> -n argocd --type merge -p '{"operation":{"sync":{}}}'` on the installation host. `--no-resync` turns the automatic start off. |
| `up` stops at a tier role | `cteraops check-account`: it names the missing policy and writes the command. |
| The admin host is unreachable from the laptop | `cteraops verify-admin`: a timeout is the security group or the route, a refusal is the listener or the targets. On a dual-network site a timeout is also your firewall, a missing return or static route on the Transit Gateway, or a laptop range that is not in `lb_ingress_cidrs`. |
| `node-idp-egress` or `dns-records` fails on a dual-network site | The second apply has not run (`terraform output transit_gateway_next_step` still names a waiting attachment), the static route for the routable /26 is missing, or your firewall does not admit the three NAT addresses. Finish Step 4.3, then run `cteraops up` again. [networking.md](../docs/networking.md), section 12, lists the symptoms. |
| A secret must change | Change it in the secret manager. The certificate: as in the certificate row above, with your own sign-in. |

Never change anything on the cluster by hand other than the one command
above. The platform reverts it.

---

## Rules

- Never change anything on the cluster by hand. The platform reverts it.
- `cteraops.yaml`, `customer-config.yaml`, `terraform.tfvars`,
  `backend.hcl` and `.cteraops/` are site files. Never put them in a
  repository, and never send a file that holds secrets anywhere.
- Never keep a private key in the site folder. `cteraops cert prepare` writes
  `tls.crt` and `ca-bundle.pem`, which hold certificates only.
- Keep the copy of the site files (Step 4.2) current.
- When anything fails, run `cteraops diagnose` and `cteraops verify` and send
  `diagnose-report.json` and `.cteraops/verify-report.json` to CTERA, with
  the exact command and its full output.

---

## Troubleshooting

| Message | Cause and fix |
|---|---|
| `ERROR: the enrollment key is not valid` | An incomplete paste, a space, or an expired key. Copy it again from the Hub. |
| `FAIL tier role access (...) is not allowed: ec2-instance-connect:SendSSHPublicKey, ssm:StartSession` after the build, with a tier policy that limits these to the installation host by its `Name` tag | Known false FAIL on platform release 1.0.12: `check-account` tests the host without its tags. It does not block the install (`up` does not run `check-account`). Do not widen the policy as the message suggests. To confirm the roles: `aws iam simulate-principal-policy --policy-source-arn <tier role ARN> --action-names ssm:StartSession ec2-instance-connect:SendSSHPublicKey --resource-arns <host instance ARN> --context-entries "ContextKeyName=ssm:resourceTag/Name,ContextKeyValues=<prefix>-platform-bastion,ContextKeyType=string" "ContextKeyName=aws:ResourceTag/Name,ContextKeyValues=<prefix>-platform-bastion,ContextKeyType=string"` prints `allowed` for each. |
| `site: default (no cteraops.yaml)` | You are not in the site folder (expected only before `init`, for example in Step 1.3). |
| `cteraops` is not recognized | Step 1.3, item 3, then open a new terminal. |
| `unrecognized arguments: --version` | An older `cteraops` earlier on the PATH. `cteraops doctor` names it; remove it or put `.ctera/bin` first. |
| `cteraops --version` prints `0.0.0.dev0` or a version the bootstrapper did not install | A copy installed with `pip` is earlier on the PATH. `Get-Command cteraops -All` (Windows) or `which -a cteraops` lists every copy; put `.ctera/bin` first (Step 1.3, item 3) and open a new terminal. |
| `No valid credential sources found` / `NoCredentials` | The terminal has no AWS sign-in, no profile or no region, or it expired. Set `AWS_PROFILE` and `AWS_DEFAULT_REGION`, `aws sso login`. |
| `UnrecognizedClientException: The security token included in the request is invalid` | The access keys in use have expired: keys pasted from the AWS access portal, or old keys in the profile `AWS_PROFILE` names in `~/.aws/credentials`. Paste fresh keys from the portal (Step 1.1), or `aws sso login` with an SSO profile. `aws sts get-caller-identity` shows which sign-in the terminal uses. |
| `EntityAlreadyExists` on the provisioner role, or `BucketAlreadyOwnedByYou` on the state bucket (first two applies) | The account held a site with this prefix before. Step 4.2, "An account that held a site with this prefix before". |
| `assuming ... was refused` right after Step 1.4 | A new trust policy can take a minute to apply. Run the check again; if it still fails, the role's trust policy does not name the role or user you signed in with (Step 1.4). |
| `no hostnames to check` from `cteraops cert prepare` | It ran outside a site folder. Add `--host <admin host> --host <user host>` (Step 1.3). |
| `Cannot assume IAM Role ...-platform-provisioner ... AccessDenied` (Terraform) | Your sign-in is not the one that created the provisioner role. Add your role to `assume_principal_arns` and apply `bootstrap-provisioner` again with admin credentials (Step 4.2). |
| NLB create refused: `ec2:GetSecurityGroupsForVpc` | The provisioner role predates this release. Apply `bootstrap-provisioner` again with admin credentials; `check-account` states it before the build. |
| The third apply ends with `Apply complete` and a `transit_gateway_next_step` output (dual-network site) | Expected: the attachment waits for the gateway owner. Step 4.3. |
| Terraform refuses the Transit Gateway (dual-network site) | The site's own account owns it: the gateway belongs in a different AWS account, shared with the site's account. Or it is not found: it is not shared with the site's account yet, or the share is not accepted. |
| Terraform refuses a range (dual-network site) | A routable range outside `10.0.0.0/8`, `172.16.0.0/12` and `192.168.0.0/16` (such a site uses one range); a private internal range; a range with host bits set; an allowed ingress range or a NAT route equal to or inside the routable /26. A range that contains the /26 is accepted. |
| A route is refused at the third apply (dual-network site) | The routes-per-table quota (default 50): every NAT route and every allowed ingress range is one route, and a route that names a list counts as the list's full size. Narrow the lists or ask AWS for a higher quota. |
| One Portal or DirectIO host is unreachable (dual-network site) | Its range is outside the ranges pods may reach (for example another private block than the /26's): add it with `cteraops configure-tf` and apply again. Or it lies in `10.100.0.0/16` or `172.20.0.0/16`, one of which the cluster keeps for its own services. |
| `MalformedPolicyDocument` ... `Cannot exceed quota for PolicySize` | A hand-written policy over the 6,144-character limit of an inline role policy. Attach the policy `check-account` wrote; it is within the limit. |
| `LimitExceeded` on `put-role-policy` / `create-policy-version` | The role already has the maximum number of policy versions or inline policies. Delete the oldest unused version or an unused inline policy, then attach again. |
| `ResourceNotFound` on a secret or `PutSecretValue` `AccessDenied` | The secret name carries the site prefix: `<prefix>-platform/<name>`. The write runs with your own sign-in, not a tier role: it needs `secretsmanager:PutSecretValue` on that secret (Step 6.4, [certificates.md](certificates.md#replace-the-gateway-certificate)). |
| `The instance type ... is not supported` / `mg7.large` | The size is not offered in the region (or mistyped). `init` and `check-account` check it; use a size the region offers. |
| `cteraops up needs <secrets> and this run has no terminal to ask` | `up` cannot ask without a terminal. Run it in a terminal, or supply the secrets with `--sensitive-intake-file <path>` (Step 5.3). |
| `FAILED: connector 'oidc' is declared in customer-config but its credential is missing from the sensitive intake ...: connectorClientSecret` | The identity provider's client secret did not reach the site (for example a secrets file without `connectorClientSecret`). Run `cteraops up --version <release>` again and answer the question. |
| `Cannot run at the <tier> tier: assuming ... was refused for your sign-in` | Your AWS sign-in is not in that tier role's trust policy, or its time-limited access ran out. The account's IAM administrator adds it to all three roles; then run `cteraops up --version <release>` again, which resumes at the stopped phase. |
| `... is not allowed: s3:PutObject` / `elasticloadbalancing:DescribeTargetHealth` (tier role) | The role lacks the tier access policy. `check-account` writes it for your partition and prints the command. |
| `the certificate chain ... does not verify` / `UNABLE_TO_VERIFY_LEAF_SIGNATURE` / the gateway gate fails | `tls.crt` holds the leaf only, or the CA bundle is missing the root. `cteraops cert prepare`; Step 5.3 and [certificates.md](certificates.md). |
| Dashboards, the workflows server or `gateway-routes-gate` crash-loop right after the platform starts | The platform's components do not trust the gateway's certificate: `sso.caBundle` is missing or wrong. `cteraops diagnose`, then the certificate row of Part 9. |
| An application stays `OutOfSync`, its last operation `Failed`, long after the cause is fixed | ArgoCD does not retry a spent operation on the same revision. `verify-platform` starts it again once (Part 9). |
| `-- site-key-confirm: waiting for your sign-in`, exit code 3 | The normal end of the first `up`, not a failure. Step 6.2. |
| `kubectl: command not found` on `login` or `tunnel` | They ran before the first `up` finished. Run `up` first (Step 6.1). |
| The sign-in page shows `ERR_NAME_NOT_RESOLVED` during `login` | The admin host has no DNS record. Step 5.1. |
| `verify-admin`: `fronting-lb-reencrypt  FAIL ... WinError 10061` | The host names point at `127.0.0.1` in the laptop's hosts file. Remove the lines, or run `up` with `--tunnel` (Step 6.2). |
| `verify-admin`: `no answer at all (a timeout)` | Packets are dropped: the load balancer's security group does not admit the range your traffic arrives from (a VPN may translate it), or there is no route. The message prints the ranges the site admits and this machine's source address. |
| `verify-admin`: `the address answered and refused the connection` | The route and the security group are fine; the load balancer's listener on 443 or its targets are not (check target health). |
| `https://<org>.okta.com is the Okta organization's address` | The issuer must be the authorization server's, `https://<org>.okta.com/oauth2/<id>`. |
| `ERROR: tenant <tenant> is new: name its applications with --apps` | Add `--apps insightai` (Step 7.1). |
| `ERROR: tenant <tenant> is new: name how many files and folders it is expected to hold with --filesystem-elements N` | Add `--filesystem-elements <count>` with the customer's estimate (Step 7.1). Nothing was delivered. |
| `WARNING: this site's infrastructure declares no route for the AI services` | The site has no Bedrock and no AI endpoint door. Add the route, or tell the customer the AI features are off ([aws-govcloud-ai.md](aws-govcloud-ai.md)). |
| `verify-login` passes and the tenant shows no data | The portal id was not the Portal's own (the default is 1). Pass `--portal-id <id>`. |
