# Connecting the CTERA Portal to a site in AWS

**Audience:** the Portal administrator and the network team, with the
engineer installing the site. Part 0 of [install-aws.md](install-aws.md)
(row 0.10) lists what to settle a week ahead; Step 7.2 is the day's
procedure.

The Portal and the platform call each other. Both directions, and a few
things only the Portal's own servers can see, went wrong on the GovCloud
install (`dojtest`, 2026-11-24 and 11-25). This page is the checklist, in
the order the failures came.

## What talks to what

| From | To | Port | Used for |
|---|---|---|---|
| The Portal's application servers | The platform's **user host** (the load balancer) | 443 | Launching users into Insight, fetching upload credentials. The Portal's Java runtime validates the certificate with its **default trust store**. |
| The Portal's messaging and Kafka Connect servers | Amazon S3 in the platform's region | 443 | The Portal's notifications reach the platform through the tenant's `fs-input` bucket. Connect fails with a 500 and `Failed to get files list` when S3 is unreachable. |
| The platform (through its NAT addresses) | The Portal | 443 | The platform calls the Portal back. The platform validates the Portal's certificate against its own CAs and `sso.caBundle`, never the system store: the root that signed the Portal's certificate goes into `sso.caBundle` ([install-aws.md, Step 7.2](install-aws.md#step-72--connect-the-portal)). |
| Users' browsers | The user host and the admin host | 443 | The product |

Nothing else.

## 1. The Portal build

The Insight connector needs a Portal build that carries its fixes. Portal
**8.4.60 does not**: the connector fails with `Invalid DNS name` when its
endpoint is saved. `TO CONFIRM`: the first build that carries the fixes
(ask CTERA, and write the number here before the install day). Check the
Portal's version first, in the Portal's own About page, and upgrade before
the install day, not on it.

## 2. A network path both ways

The Portal and the platform are in different VPCs or networks. Settle,
**before** the install:

- **The route.** Transit Gateway or VPC peering between the Portal's
  network and the platform's. The Portal's range is in `lb_ingress_cidrs`.
- **Route tables** on both sides toward each other's range.
- **Security groups and network ACLs.** The platform's load balancer admits
  the Portal's range on 443 (it is `lb_ingress_cidrs`); the Portal's
  application servers may call out on 443.
- **DNS.** The Portal's servers resolve the **user host** to the load
  balancer's address. A name that resolves on your users' network and not
  on the Portal's VPC is the most common reason the connection test fails.

## 3. The Portal's S3 egress

The messaging and Kafka Connect servers write the tenant's notifications to
S3. A security group on those servers that allows only the Portal's own
network blocks them. Give them the region's S3: a **gateway endpoint** in
the Portal's VPC (routes added to the route tables of their subnets) or a
NAT, and a security group that allows outbound 443 to the S3 prefix list.
Symptom when missing: Kafka Connect returns 500 and the connector log says
`Failed to get files list`.

## 4. Prove it from the Portal's network

Before anyone enters a key, run the check from a Portal server (or any
machine in the Portal's network). It sends a few HTTPS requests and writes
nothing; paste the whole output to the person installing the site.

Linux (bash, needs `openssl`, `curl`):

```bash
./portal-side-check.sh <admin host> <user host> ca-bundle.pem
```

Windows (PowerShell 7 or later):

```powershell
pwsh .\portal-side-check.ps1 -AdminHost <admin host> -UserHost <user host> -CaBundle ca-bundle.pem
```

Both live in `customer-docs/scripts/`. They check, for each name: that it
resolves; that port 443 answers (a **timeout** means packets are dropped:
the load balancer's security group does not admit this machine's range, or
there is no route; a **refusal** means the address answers and nothing
accepts); the certificates the server sends and whether they verify against
your CA bundle (one certificate served means the leaf only: the
intermediates are missing); and that the sign-on endpoint answers with its
own issuer. They print this machine's source address: the load balancer
must admit the range that traffic arrives from.

`TO CONFIRM` on a real Portal server; the PowerShell version has been
parse-checked only.

**Check:** the script ends with `ALL PASSED`.

### The initial-load preflight, on every Portal server

Once the tenant is ready, and before Insight is configured in the Portal,
run `customer-docs/scripts/preflight-check.sh` as root on every Portal
server. It only reads: no file, setting, job or key is changed.

```bash
sudo bash preflight-check.sh <user host>/<tenant> <region> [expected Portal version]
```

`<region>` is the site's region, where the tenant's bucket is. The Portal
version defaults to `8.4.4000.73`. What it checks depends on what the
server runs:

- **A database server** (the main or a replica): the `ctera-insight-initial-load`
  package, its job definition and Docker image, `jq`, `curl`, `docker`,
  `nomad`, `consul` and `psql`, the export and log directories (group
  `ctera`, mode 2775, 20 GB free), the Nomad node and Consul KV, the
  database (a replica must be under 3600 s behind), `sdconv`, and the
  network.
- **The server that runs Kafka Connect:** the connectors and the network.
  The live stream writes to S3 from this server, so its S3 line must pass,
  or nothing reaches the tenant after the initial load.

Each line is `PASS`, `WARN`, `FAIL` or `INFO`; the exit code is 1 when
anything failed.

**Check:** every server ends with `READY`. Fix each `FAIL` line before the
key pair is entered.

## 5. The tenant's keys, the portal id, the first data

1. After `cteraops tenant apply`, give the tenant's key pair to the Portal
   admin (an audited read, never a file):

   ```
   cteraops tenant portal-keys --name <tenant>
   ```

   The Portal admin enters it in the Portal's Insight settings. Saving them
   runs the Portal's own connection test (this is where a certificate its
   Java runtime does not trust fails).

2. Verify the sign-in end to end with the Portal's **own portal id**. Ask the
   Portal admin: the tenant shows a user only that portal's documents, and
   with the wrong id the check passes and no data appears. The default is
   `1`; on `dojtest` it was `10`.

   ```
   cteraops tenant verify-login --name <tenant> --portal-id <id>
   ```

3. **The first data takes up to an hour.** Ingestion is driven by an hourly
   workflow; a new tenant's `[WARN]` rows (indices not written, schedules
   without a successful run) are expected until it has run once. Check again
   with `cteraops tenant verify --name <tenant>`.

## When it does not work

| Symptom | Cause and fix |
|---|---|
| Connection test fails on save, certificate error | The Portal's Java trust store lacks the CA of the user host's certificate. Use a public CA, or install the internal CA in the Portal's trust store. |
| `Invalid DNS name` on save | The Portal build predates the connector fixes (section 1) |
| The Portal cannot resolve the user host | DNS of the Portal's network (section 2) |
| The check script times out on 443 | Security group or route (section 2) |
| Kafka Connect 500, `Failed to get files list` | The messaging servers cannot reach S3 (section 3) |
| `verify-login` passes, the tenant is empty | Wrong portal id (section 5) |
| No data an hour after the first upload | `cteraops tenant verify --name <tenant>`; the hourly ingestion workflow and the `fs-md` pipeline (CTERA support has the diagnosis) |
