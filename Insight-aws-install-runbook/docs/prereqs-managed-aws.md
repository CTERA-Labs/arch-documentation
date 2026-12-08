<!--
  Maintained BY HAND, validated by CI: generators/validate_registry.py
  cross-checks this document against registry/registry.yaml and
  prereqs.yaml — every prerequisite applicable in this mode AND on this
  cloud must have its P-section here, every P-ref must exist in the
  registry's prereq list, and every appendix referenced from a P-section
  must exist. When a prerequisite changes, update the P-section, the
  Section 3 checklist row, and the appendix TOGETHER (AGENTS.md carries
  the triage flow).

  This is the CTERA-MANAGED instance for Amazon Web Services. Its
  sibling prereqs-unmanaged-aws.md carries the same P-refs with Section
  5 absent and Section 6 re-authored as customer obligations; the Azure
  editions (prereqs-managed-azure.md, prereqs-unmanaged-azure.md) carry
  the same P-refs in Azure form. Three prerequisites have no AWS
  counterpart and are deliberately absent here (P-21, P-26, P-39 — the
  numbers stay reserved). AWS GovCloud (US) differences appear as boxed
  notes where they apply.

  Voice rules (user-settled): customer-facing, present tense, no
  internal tool/repo names, no war stories, no lecturing. "Installation
  host" not bastion; "readiness checks" for preflight phases; OIDC
  concepts in the body, Entra specifics in Appendix A.
-->

# CTERA Insight Platform — Installation Prerequisites and Verification Guide

**Cloud:** Amazon Web Services · **Infrastructure:** CTERA-managed
This document ships with each release and applies to the release it accompanies. AWS GovCloud (US) differences are boxed inline where they apply.

---

## 1. About this document

This document lists everything your organization puts in place so that the CTERA Insight platform installs and runs in your AWS account — and, for each item, **where in the process it is verified**. Nothing on this list is assumed silently: every prerequisite is either checked automatically at a named point in the installation, or explicitly confirmed by you before install day, and this document tells you which, item by item.

It is written to be attached to a statement of work. Section 3 is the one-page checklist; Sections 4–9 give each item in full; Section 10 lists the concrete values and files you hand over; Section 11 is the confirmation record. Appendix A contains worked, copy-paste-ready examples for AWS.

Every item is **required** unless marked **Conditional** (applies only where the feature or equipment is in scope for your agreement).

**Who does what.** Five parties appear throughout:

| Party | Responsible for |
|---|---|
| **Your identity administrator** | Your identity provider (Microsoft Entra ID in the worked examples): the sign-on client and its authorization values |
| **Your IAM administrator** | The AWS account's IAM: the three platform access roles, and the provisioner role the infrastructure build runs as |
| **Your infrastructure team** | The AWS account, the infrastructure build (Terraform, three applies), quotas, and the network |
| **Your network team** | DNS, TLS certificates, load balancing, mail relay, the route to your identity provider, and any firewalls in the path |
| **The CTERA installing engineer** | Everything on the installation host and the cluster, on install day and after |

---

## 2. How verification works

The installation is a sequence of gates. Each gate runs at a defined moment, under a defined identity, and produces a report you can read and keep. A prerequisite that is not in place does not cause a mystery three days later — it stops the process at its gate, with a message that names the item in this document.

| Verification stage | When it runs | What it is |
|---|---|---|
| **Your confirmation** | Before install day | Items no tool of ours can see (inside your directory, your IAM, your PKI, your office network). You walk them in Section 11 and confirm each one. |
| **Infrastructure build** | Before install day | Your team applies the platform Terraform: three applies in order (the provisioner, the state backend, the environment). Missing permissions or inputs fail here, in your own run, before anyone travels. |
| **Arrival connection** | Install day, first step | The engineer's tooling assumes the platform's admin role from their own AWS sign-in and connects to the installation host over the AWS Systems Manager channel. A role that does not trust them, or lacks a channel permission, surfaces here — on the laptop, in seconds, naming the missing trust or action. |
| **Host provisioning gate** | Install day, right after arrival | Eight checks run on the installation host inside the engineer's admin session: cluster sign-in, cluster reachability, a public image pull that must fail, an internet connection that must fail, a scheduling test, no standing cluster credential on disk, no passwordless root, and the site's bundle store readable with the host's own identity. A host that can reach the internet is a failed installation. |
| **Readiness checks — cluster** | Install day, before installation begins | An automated suite run from the installation host, as the installing engineer. It actively exercises the cluster: pushes a test image, schedules a test pod, binds a test volume, writes and reads a test secret. Produces the readiness report. |
| **Handover validation** | Install day, when your files are first read | The installation reads your answers file, certificate, and sign-on details, and validates them before touching anything. |
| **Readiness checks — maintenance** | At installation, immediately after the access model is applied — and again whenever it is reapplied | Confirms the maintenance role holds exactly its intended scope — no less, and no more. Runs automatically as the access-model step's own postcondition (as the maintenance tier itself, via a scoped session — no maintenance person is needed), and is rerunnable before any ceremony. |
| **Readiness checks — platform** | After the platform's access model is applied | The same automated suite, now run **as a day-to-day operator's own sign-in**, proving the standing access model works for real people. |
| **Platform verification** | After platform deployment | Confirms every platform component is healthy and that what was delivered matches what your answers file asked for. Includes an in-cluster storage round-trip against the platform's buckets. |
| **Administrative-plane verification** | After platform verification | Run from the engineer's laptop **in your network**: browses the administrative addresses the way your admins will — real name resolution, your load balancer in the path, the served certificate chain checked against your CA bundle. Stops at the sign-on form; no credentials are entered. The engineer's machine must sit in a network allowed to reach your load balancer and resolve your DNS. Where the platform has no load balancer, or the machine has no such access, the engineer asks for the installation host's tunnel instead (`--tunnel`); the report records which path it took, and a tunnel run reports the load balancer, the DNS records and the chain served through them as not verified on that run. |
| **Readiness checks — tenants** | Before tenants are created, and on every later readiness run | Confirms the search cluster is fully healthy before tenant onboarding. Once tenants exist, it also runs every tenant's own verification and proves that everyday operators can start nothing in a tenant's namespace but that tenant's verification and acceptance runs. |
| **First sign-in** | Handover | The first real administrator signs in through your identity provider from your network. This is the earliest point that can prove the sign-on registration end to end. |
| **First use** | Operations | Features that touch your equipment (activation mail, AI features, portal uploads) prove their prerequisites the first time they run. |

**Six items only you can see.** For six prerequisites — P-01, P-02, P-05, P-27, P-28, P-29 — no earlier automatic check is possible: they face reality at first sign-in, first use, arrival, or on an expiry date. These carry the ⚠ mark in the checklist and are the reason Section 11 exists.

---

## 3. Prerequisites at a glance

| Ref | Prerequisite | Owner | Needed by | Verified |
|---|---|---|---|---|
| P-01 ⚠ | Sign-on client registered in your identity provider | Identity administrator | Before install day | Your confirmation; proven at first sign-in |
| P-02 ⚠ | Platform authorization values defined and assigned | Identity administrator | Before install day | Your confirmation (incl. token walkthrough); proven at first sign-in |
| P-03 | Access roles created, ARNs handed over, people trusted | IAM administrator | Before the infrastructure build | Arrival connection + readiness checks (run as the real people) |
| P-04 | Installing engineer holds cluster-admin for the install window | IAM administrator | Install day | Readiness checks — cluster |
| P-05 ⚠ | Named owner for the two expiry dates | You (organizational) | Before install day | Your confirmation; faces reality on the expiry date |
| P-06 | The provisioner role, created from the reviewed policies | IAM administrator | Before the infrastructure build | The build itself — every apply runs as it |
| P-07 | Terraform state access | Infrastructure team | Before the infrastructure build | The build itself — a gap fails the first init |
| P-08 | Runner workstation ready; build booked | Infrastructure team | Before the infrastructure build | The build itself |
| P-09 | Account quota headroom | Infrastructure team | Before install day | Partly the installation (live scale-up test); growth headroom is your confirmation |
| P-10 | Build input values decided and provided | You + CTERA | Before the infrastructure build | Build planning; region and environment cross-checked at readiness |
| P-11 | Node groups to specification | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — cluster and platform |
| P-12 | Network policy enforcement | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — cluster (live blocking test) |
| P-13 | Cluster identity issuer | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — cluster |
| P-14 | Default storage class | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — cluster (live volume test) |
| P-15 | Private container registry, push and pull | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — cluster (live push + pull test) |
| P-16 | Secrets vault and its access identity | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — cluster (live write + read test); re-proven at platform stage |
| P-17 | Search storage and its network path | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — platform (facts); platform verification (in-cluster round-trip) |
| P-18 | Standing access model (operators, maintenance) | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — maintenance (as the tier itself) and platform (as a real operator) |
| P-19 | Infrastructure facts on the installation host | Infrastructure build (declared outcome) | Produced by the build | Host provisioning gate; readiness checks — cluster and platform |
| P-20 | The cluster reaches the identity provider | Network team | Before install day | Readiness checks — cluster (live connection test) |
| P-22 | Two permanent platform hostnames chosen | You + CTERA | Before P-01 is created | Readiness checks — platform; immutable after install |
| P-23 | DNS records where your users resolve names | Network team | Before handover | Administrative-plane verification, then first sign-in |
| P-24 | TLS certificate for both hostnames, with key and CA bundle | Network team | Before install day | Handover validation, administrative-plane verification, first sign-in |
| P-25 | Load balancer rules (passthrough, or re-encrypt sending the hostname) — *Conditional* | Network team | Before handover | Administrative-plane verification, then first sign-in |
| P-27 ⚠ | Mail relay — *Conditional* | Network team | Before tenant activation | Your confirmation; proven at first activation mail |
| P-28 ⚠ | AI endpoint and key, or Claude on Amazon Bedrock in your account — *Conditional* | You | Before first AI use; Bedrock's account side before install day | Readiness checks (the cluster reaches the endpoint, or Bedrock's private endpoint); handover validation (HTTPS from a node; the Bedrock site role's call to each approved model); proven at first AI call |
| P-29 ⚠ | Engineer's access to the installation host | IAM administrator | Install day | Your confirmation; proven at arrival connection |
| P-30 | kubectl on the installation host | Installation tooling (provisioning) | Install day | Host provisioning gate; readiness checks — cluster (tool gate) |
| P-31 | Answers file complete; decisions recorded | You + CTERA | Before install day | Readiness checks + handover validation |
| P-33 | Bring-your-own VPC properties — *Conditional* | Infrastructure team | Before the infrastructure build | The build's planning step (completeness); host provisioning gate and readiness checks (the properties, live) |
| P-34 | Upload vending identity for the tenants store | Infrastructure build (declared outcome) | Produced by the build | Readiness checks — platform (facts); proven end-to-end at first vended upload |
| P-35 | The cluster reaches each Content Services tenant's Portal over HTTPS — *Conditional* | Network team | Before a Content Services tenant's first apply | Your confirmation; the tenant's verification (the collector's reads, the access map) |
| P-36 | Each Content Services tenant's sign-in application at your identity provider — *Conditional* | Identity administrator | Before a Content Services tenant's first apply | `cteraops tenant verify-login --cs` (a real browser sign-in) |
| P-37 ⚠ | Each Content Services tenant's Portal admin account, DirectIO keys and Enterprise Search settings — *Conditional* | Your Portal administrator | Before a Content Services tenant's first apply (the search settings: after it) | Your confirmation; `tenant secret status`; the tenant's verification |
| P-38 ⚠ | Transit Gateway for a dual-network site — *Conditional* | Network team | Before the interview (the /26, the gateway's id); before the build (the gateway shared); as soon as the interview has run (the firewall, in and out; DNS); after the first apply (accept the attachment, the static route; the installer then applies again) | Readiness checks — cluster (the identity-provider and AI-endpoint connection tests); administrative-plane verification (both hostnames); your confirmation |

*P-21, P-26 and P-39 exist only in the Azure editions of this document (the Azure management endpoint, datacenter DNS forwarding for a storage private endpoint, and the tenants store's Data Lake private endpoint — none has an AWS counterpart); P-32 exists only in the customer-provided-infrastructure edition (the bundle store is built for you here, Section 6). The reference numbers are kept stable across every edition.*

---

## 4. Identity and access prerequisites

Platform sign-on is standard OIDC: your identity provider stays the sole authority, the platform is one more registered client, and each administrator's platform authorization arrives as a claim in their sign-in token. Registering an OIDC client is routine work for an identity team — this section states what the platform needs from that registration; the Microsoft Entra and Okta walkthroughs are in Appendix A. The platform holds no permission to read your directory — by design — which is why the first two items rely on your confirmation and are proven end to end only when a real person signs in.

Cluster access is separate from sign-on, and on AWS it is **your IAM roles**: people administer the cluster as themselves, through roles your IAM administrator creates and controls, and the infrastructure build binds those roles to the cluster without ever creating or modifying them. That separation is why the IAM administrator appears as their own party.

### P-01 — Sign-on client registration ⚠

**Required.** An OIDC client for platform sign-on is registered in your identity provider, restricted to your organization's accounts, with: the callback address `https://<admin-host>/dex/callback` registered exactly, on the administrative hostname you chose for this AWS site (P-22); a client secret issued (in Entra, secret lifetime is capped at 24 months — record the expiry with the P-05 owner); consent granted for the requested sign-in permissions; and sign-in restricted to explicitly assigned people.

On AWS this registration is useful only when the cluster has a route to your identity provider (P-20). A site that declares no route runs sign-on on the platform's own password database, and the registration waits until a route exists. It is not needed on install day: once the route exists, `cteraops sso apply` adds the identity provider to the installed site, asking for the issuer, the client ID and the client secret and testing them before anything changes.

If your policy will not grant the session-renewal permission, record the explicit decision to run without it in the answers file — a permission that is requested but not consented fails every sign-in.

**Why.** This registration is how your administrators sign in to the platform with their own corporate identities. With it in place, the only local platform account is the built-in emergency administrator, which you may switch off (P-31). A site with no route to the identity provider signs on with the platform's own password database instead, as stated above.

**Verified.** By your confirmation before install day. The installation confirms the client id, secret, and callback address once the platform is up.

**Where a miss surfaces.** At **first sign-in**: missing consent appears as "approval required" errors; a wrong callback address as a redirect error; a mistyped secret as a generic sign-in failure. None of these can be seen earlier by any tooling of ours — which is why this item is confirmed, not assumed.

**You provide.** Client ID and the issuer URL — in the answers file; the client secret value — entered when the installer asks for it at the start of the install.

**Worked example.** [Appendix A.1](#a1--sign-on-client-registration-p-01).

### P-02 — Platform authorization values defined and assigned ⚠

**Required.** Two authorization values are defined on the sign-on client and assigned to your administrators through your normal mechanism. The values' names are **yours to choose** to fit your naming standard (`platform-admin` and `platform-viewer` are the defaults); the answers file (P-31) records which of your values maps to which of the two platform roles.

Whatever your identity provider, the values reach the platform the same way: in a claim named `roles` in the sign-in (ID) token, with the person's email address in `preferred_username`, and with no scope requested beyond `openid profile email offline_access`. Microsoft Entra does this with app roles; Okta with a `roles` claim on a custom authorization server (Okta API Access Management). The provider also accepts the standard request for a fresh sign-in (`prompt=login`): every interactive `cteraops login` asks for the person's credentials.

Complete the token walkthrough in Appendix A.2 once: sign in through the temporary test redirect, confirm your values arrive in the token, then remove the temporary redirect again.

**Why.** These two values are the platform's entire administrative permission model. A person without one signs in successfully and can do nothing.

**Verified.** By your confirmation, including the token walkthrough.

**Where a miss surfaces.** At **first sign-in** — and misleadingly: an assignment that did not take effect produces a successful sign-in with no permissions. The walkthrough exists because this symptom points nowhere near its cause. (Entra has three assignment rules that all produce exactly this — see Appendix A.2.)

**Worked example.** [Appendix A.2](#a2--authorization-values-and-assignment-with-token-walkthrough-p-02).

### P-03 — Access roles created, handed over, and trusted

**Required.** Three IAM roles exist in the AWS account: **platform admins** (required), **maintenance**, and **everyday operators** (both optional — a small site may point all three tiers at the admins role). Each role's **trust policy** names the people who hold that tier — their SSO permission-set role or their IAM user, never an assumed-role session ARN — and each role carries the small **access policy** from Appendix A.3: the channel to the installation host, the cluster's connection facts, and write access to the site's bundle store. The three role ARNs are handed to CTERA for the infrastructure build inputs (P-10). The installing engineer is trusted by the admins role **before install day**.

The role names are yours to choose, with one constraint: they must not begin with the platform's naming prefix followed by `-platform-` (for the default prefix, `ctera-platform-`). That range is the set of IAM names the provisioner role (P-06) is allowed to create and modify; an access role inside it could be rewritten by the infrastructure build, which is exactly the separation these roles exist to keep.

**Why.** These roles are the only path to the cluster and the installation host: the shell channel, cluster administration during installs, read-only observation day to day, and maintenance operations are all granted through them. No other administrative credential exists — no access key, no kubeconfig file, no SSH key.

**Verified.** Progressively: the engineer's tooling proves it can assume the admins role and use its channel permissions at **arrival**, in seconds, naming any missing trust or action; the admins role's cluster-admin binding is proven by the **cluster readiness checks**, which run as the installing engineer personally; the operators role is proven by the **platform readiness checks**, which run as a day-to-day operator personally.

**You provide.** Three role ARNs; confirmation the engineer is trusted by the admins role.

**Worked example.** [Appendix A.3](#a3--access-roles-p-03-p-04).

### P-04 — Installing engineer holds cluster-admin for the install window

**Required.** Installation runs as a **named person** holding cluster-admin authorization, granted through the platform admins role: the person's own AWS sign-in is trusted to assume it, and the infrastructure build gives that role an EKS access entry with the cluster-admin access policy. Two arrangements work: standing trust, or trust granted before installation and removed after handover (and re-granted for upgrades and repair). No credential file is involved anywhere — the person's own AWS sign-in is the credential, and every role assumption lands in CloudTrail under their name.

**Why.** Installing the platform creates cluster-wide resources that Kubernetes only lets an existing administrator create. After handover, day-to-day operation runs read-only; cluster-admin is used only inside install and maintenance windows.

**Verified.** The **cluster readiness checks** probe this directly, as the person, before anything is installed.

**Where a miss surfaces.** At the readiness gate, with the missing authorization named — or, if checks were somehow skipped, as "Forbidden" errors on the first installed component.

**Worked example.** [Appendix A.3](#a3--access-roles-p-03-p-04).

### P-05 — A named owner for the two expiry dates ⚠

**Required.** A named person or team in your organization owns two dates: the sign-on client secret's expiry (at most 24 months from creation, per Entra) and the TLS certificate's expiry (P-24). Both dates are in your operational calendar with that owner's name against them.

**Why.** Both expiries are silent. When the client secret lapses, **all administrator sign-in stops that day**, with no prior warning from the platform. Certificate renewal is routine and needs no downtime — but only if someone is watching the date.

**Verified.** By your confirmation only — there is no setting a tool could read for this.

**Where a miss surfaces.** On the expiry date itself, as a platform-wide sign-in outage.

---

## 5. The infrastructure build

Your infrastructure team applies the platform Terraform before install day. It is their change-managed step; the install cannot start until the environment exists. On AWS the build is **three applies in order** — the provisioner role (once, with admin credentials), the Terraform state backend, and the environment itself (both as the provisioner) — and it runs in **a delegated corner of your account**: nothing is applied with your admin rights except the one-time creation of the fenced role every later apply runs as. These items make the build succeed on the first attempt.

### P-06 — The provisioner role, created from the reviewed policies

**Required.** A **provisioner role** exists in the account, named `<prefix>-platform-provisioner`, whose rights are the three policy documents and whose ceiling is the permissions boundary shipped with the platform Terraform — the `bootstrap-provisioner` directory and its README. The same directory holds a fifth document, the **workload boundary**: the ceiling of every role the provisioner creates. Your IAM administrator reviews those five files, then either applies that directory once with admin credentials (the files are rendered and applied as-is — what was reviewed is what runs) or creates the same role from them through your own change process. Every later apply assumes this role and nothing else. A dual-network site (P-38) adds permissions to the same reviewed policies; A.4 lists them.

What the reviewed policies grant, in one paragraph: infrastructure rights that are tag-fenced (resources must be born carrying the platform's project tag, and only resources carrying it can be modified or deleted), IAM writes name-fenced to `<prefix>-platform-*` (every role it creates carries the workload boundary, so no role the build creates can be an admin role: each holds at most the site's compute, cluster, secrets and buckets and calls to any Amazon Bedrock model, and nothing in IAM), cluster rights name-fenced the same way, the cluster's OIDC provider (the sign-in provider of its service accounts) tag-fenced like the infrastructure, exact-name grants on the four buckets the build owns — the state bucket (its configuration and the state objects), and the bundle store and the two platform data buckets of P-17 (configuration only: no object is read or written, with one exception, the right to delete the backup bucket's objects so that a tear-down can empty it) — and a boundary that denies IAM user and access-key creation, boundary tampering, organization and account-level settings, any boundary on a new role other than the workload boundary, and every change to the role's own policies, boundaries and trust — the role cannot unfence itself. It holds **no cluster access**.

**Two account checks for your IAM team**, before the first build:

- **One project tag value per site.** The fences recognize the site's resources by its project tag, `tags.project` in the variables file (A.8). Its default, `ctera-platform`, is the same for every site: when more than one site shares the account, give each its own value before its first build. Two sites with the same value can act on each other's tagged resources.
- **Your account's other OIDC providers carry a project tag of their own.** The provisioner may tag a provider that carries no project tag at all, and so bring it inside the site's fence; a provider that already carries another value is out of its reach. Tag the providers of your other clusters and pipelines once (A.4).

The roles the build creates have one limit no IAM condition can close: their trust policies. IAM has no condition on the content of a trust policy, so the provisioner could let a principal outside the site assume a site role; that principal would hold at most the workload boundary — the site's data, not the account. If your account must forbid trust outside the account, guard it on your side (a service control policy, or IAM Access Analyzer's external-access findings on `<prefix>-platform-*` roles).

The role is **re-applied**, with admin credentials, in four situations: when the region changes (the policies are region-pinned); when the identity-provider route (P-20) or the AI-endpoint route (P-28) becomes the build-created door (`route/nat` — the door's grants exist only under that route); when the network layout changes between one range and two (P-38 — the dual-network grants exist only under that layout); and when a new release of the platform Terraform changes the policy files themselves, which CTERA states with that release.

**Why.** The build creates the platform's entire standing access model (P-18) and its network. Creating an access grant requires permission to grant it, and the provisioner is the one identity that holds those rights — inside a fence your IAM team reviewed.

**Verified.** By the build itself: every apply runs as the provisioner, so a missing action fails the apply loudly, naming the one action denied. That is the fence working, not a broken environment; the fix is a narrow, recorded one-action addition to the policy, never a broad grant.

**Worked example.** [Appendix A.4](#a4--the-provisioner-role-the-delegated-corner-p-06).

### P-07 — Terraform state access

**Required.** The Terraform state backend is an S3 bucket named `<prefix>-platform-tfstate-<account>`, created by the second apply (the `bootstrap-state` directory) **as the provisioner**, before the environment's first `terraform init`. The provisioner's reviewed policy already carries the exact-name grant on this bucket, so no separate state permission is granted to anyone: whoever can assume the provisioner can read and write the state, and nobody else can. The backend configuration file the answers-file interview writes beside the variables file (`backend.hcl`) carries the bucket name, the region and the provisioner role; the environment's init takes it, and Terraform then reaches the state as the provisioner — the identity that runs the build signs in as itself and holds no permission of its own on the bucket.

The provisioner apply itself keeps its state locally, deliberately — it precedes the bucket. Keep that state file under your own change control with the variables file.

**Verified.** By the build itself: without the state bucket, the environment's very first init fails naming the missing bucket; a sign-in the provisioner role does not trust is refused when Terraform assumes the role; without the provisioner's grant, the state read is refused.

**Worked example.** [Appendix A.5](#a5--terraform-state-access-p-07).

### P-08 — Runner workstation ready; build booked

**Required.** The machine (or pipeline) that applies the build has Terraform 1.12 or later and AWS CLI version 2 installed, a signed-in session on the correct account (an SSO profile or keys — the plan fails hard if the credentials belong to a different account than the answers file names), and network egress to the AWS API endpoints and the Terraform provider download hosts. For the state backend and environment applies, that session is an identity the provisioner role trusts (P-06). The apply itself is **booked with your infrastructure team ahead of install day**.

**Verified.** By the build attempt itself.

**Worked example.** [Appendix A.6](#a6--runner-workstation-p-08).

### P-09 — Account quota headroom

**Required.** The account's regional **vCPU quota for standard on-demand instances** leaves headroom for the node groups that **grow after install day**, not just the nodes present at installation. Two groups autoscale: the processing group scales from zero, and the application group grows with load. Quota increases are a Service Quotas request with a turnaround of hours to days — settle headroom before install day, not when a scale-up stalls. The account's S3 bucket quota is also consumed by the platform — two platform buckets, the bundle and state buckets, and three per tenant — but the default of 10,000 buckets per account leaves ample room; read it rather than assume it.

**Verified.** Two-part: the processing group's ability to actually obtain a node is exercised **live during installation** — the node autoscaler is installed, a test scale-up of the processing group runs, and a refusal is reported with AWS's stated reason, including quota. The application group's *growth* headroom cannot be tested at install time — it is your confirmation, and it faces reality **weeks later in operations** as pods pending on a stalled scale-up.

**Worked example.** [Appendix A.7](#a7--quota-headroom-p-09).

### P-10 — Build input values decided and provided

**Required.** The build's input values are decided and recorded before the apply: name prefix, AWS account, region and cloud environment (public or US GovCloud — the pair must agree), the provisioner role ARN, the three access role ARNs from P-03, node instance types, the network — a VPC the build creates with one range, one it creates with two ranges (a dual-network site, P-38, whose routable /26 is from a private range), or a VPC you bring (P-33) — the route to your identity provider (P-20), whether the site offers Claude on Amazon Bedrock (P-28), Kubernetes version, and the installation host's instance type. Most are joint decisions with CTERA and overlap with the answers file (P-31).

**Verified.** Missing values fail the build's planning step; a wrong cloud environment is cross-checked automatically at the **cluster readiness checks** (the software bundle and the infrastructure each declare their environment, and a mismatch is a one-line verdict rather than endpoint errors deep into the install), and so is the region — a GovCloud region with a public-cloud bundle, or the reverse, stops there.

**Worked example.** [Appendix A.8](#a8--build-inputs-p-10).

### P-33 — Bring-your-own VPC properties — *Conditional*

*Applies only where your organization supplies the VPC instead of letting the build create it. A build-created VPC has every property below by construction.*

**Required.** The VPC you bring has: **no route to the internet** from the node, endpoint and installation-host subnets (no internet gateway or NAT route in their route tables); **interface endpoints** for STS, ECR (API and Docker), EKS, EKS Auth (`eks-auth`, the Pod Identity Agent's credential exchange), EC2, Secrets Manager, Systems Manager (`ssm`, `ssmmessages`, `ec2messages`) and Auto Scaling, with private DNS enabled so the services' names resolve to the endpoints, plus **Elastic Load Balancing** (`elasticloadbalancing`) where the platform is exposed through a load balancer (`lb_exposure` `nlb` or `target-group`), and **Bedrock Runtime** (`bedrock-runtime`) where the site offers Claude on Amazon Bedrock (`bedrock = true`, P-28); an **S3 gateway endpoint** associated with those route tables; node subnets (one per availability zone), endpoint subnets, and an installation-host subnet; and DNS resolution and hostnames enabled on the VPC. You hand the build the identifiers: the VPC, the three subnet sets, the **two endpoint ids** the storage and secrets grants are pinned to (the S3 gateway endpoint and the Secrets Manager endpoint), and the covering CIDR of the endpoint subnets.

With a VPC you bring, the identity-provider route cannot be the build-created door — your network provides the route (P-20's proxy or customer-route answers). A route to the Portal and DirectIO hosts (P-35), and to your AI service (P-28), is the same kind of exception to "no route to the internet": each is your own.

**A VPC with two ranges.** The VPC you bring may have two ranges, for example a small routable range and a large internal one. The node, endpoint and installation-host subnets are then **all in the same range**: that range is what the platform treats as "the network" (its pod-level rules admit HTTPS into it). The build reads it from your node subnets; nothing names it. The NAT gateways, the Transit Gateway attachment and every route are yours there: the build creates none of them.

**Where our load balancer sits in other subnets than the nodes** (`byo_lb_subnet_ids`, for example the routable subnets of a two-range VPC): those subnets route replies to every allowed ingress range, your network routes the load balancer's addresses to them, and the allowed ingress ranges (`lb_ingress_cidrs`) are required.

**Why.** Every storage and secrets grant the build creates is pinned to *your* VPC's endpoints, so a credential is inert outside the VPC; and the platform's zero-egress posture is a property of the routing you own. The build cannot manufacture either from a VPC it does not control.

**Verified.** Completeness at the build's **planning step** (a missing identifier fails the plan, naming it; so does a node, endpoint or installation-host subnet outside the VPC range the node subnets are in, a load balancer address outside its subnet, or two load balancer subnets in one availability zone). The properties themselves face the same live tests a built VPC does: the **host provisioning gate** proves the internet is unreachable and the bundle store reachable through the gateway endpoint; the **cluster readiness checks** pull through the registry endpoints, write through the secrets endpoint, reach the identity provider through your route, and, where the platform is exposed, prove the load-balancing endpoint resolves to an address inside the VPC and answers, and, where the site offers Bedrock, prove the Bedrock and STS names resolve to addresses inside the VPC and a pod reaches the Bedrock endpoint; the **platform readiness checks** confirm the endpoint id the grants are pinned to has the shape of a VPC endpoint.

**Worked example.** [Appendix A.16](#a16--bring-your-own-vpc-p-33).

---

## 6. What the infrastructure build creates

You do not build any of the following — the platform Terraform does. This section is a **declaration**: what exists in your account once the apply completes, and the standing access that remains. It is written for your security review, and every line of it is proven by a named verification stage — the build is not trusted, it is checked.

### 6.1 Infrastructure facts

The infrastructure states its own network in its facts. `network.cidr` is the range the cluster and the private endpoints are in: the VPC's range on a site with one range, the internal range on a dual-network site, the range of your node subnets in a VPC you bring. Three more facts appear only where they apply: `network.routableCidr` (the /26) and `network.aws.transitGatewayId` on a dual-network site, and `exposure.aws.loadBalancerAddresses` (the load balancer's pinned addresses) on a dual-network site and on a VPC you bring with pinned addresses.

After a successful apply, the following exist (all names carry your chosen prefix; every resource name begins with `<prefix>-platform-`), each proven at the verification stage named with it:

### P-11 — Node groups to specification (declared outcome)

An EKS cluster with a **private API endpoint only**, secrets encrypted with a KMS key the build creates, cluster access in access-entries mode (no `aws-auth` map), and **four managed node groups**, all Graviton (ARM), each dedicated by labels and taints:

| Group | Purpose | Notes |
|---|---|---|
| opensearch-master | Search cluster coordination | Dedicated by taint; holds the search storage grant (see P-17) |
| opensearch-data | Search data | Local-NVMe instance family; dedicated by taint; holds the search storage grant |
| application | Platform applications and the cluster's system pods | Grows with load (autoscaling) |
| flink | Stream processing | Local-NVMe instance family; scales from zero |

There is no separate system group on EKS: system pods run on the untainted application group. The two search groups also expose the node identity to their pods (instance metadata hop limit 2); every other group keeps the default of 1, so no pod elsewhere can reach a node credential.

Proven at the **cluster readiness checks** by three probes — per-group architecture, per-group taints, the data group's instance family — and at the **platform readiness checks** by a fourth: every search node belongs to exactly one managed node group per role, so the storage grant covers exactly the nodes the search cluster runs on. The processing group's ability to scale from zero is proven live during installation, when the node autoscaler is installed (P-09).

> **AWS GovCloud (US):** the local-NVMe groups use the `i8ge` family instead of `i8g`; everything else is identical.

### P-12 — Network policy enforcement (declared outcome)

Active in the cluster — the VPC CNI add-on's network-policy agent is enabled, so the isolation between tenants is real, not decorative. Proven at the **cluster readiness checks** by a live blocking test: a deny-all policy in a scratch namespace must actually stop traffic. The test watches for up to a minute, because a policy engine programs a new pod's rules seconds after the pod starts; it passes when the denial arrives and holds, and reports how many seconds that took.

### P-13 — Cluster identity issuer (declared outcome)

Enabled, with the matching IAM OpenID Connect provider — the anchor that lets platform workloads hold their own narrow IAM roles (IRSA) instead of sharing the node's. Proven at the **cluster readiness checks** (the discovery document is read and must carry an HTTPS issuer).

### P-14 — Default storage class (declared outcome)

Present, with dynamic provisioning: the EBS CSI driver add-on, under its own IAM role, creates a default `gp3` class. Proven at the **cluster readiness checks** by a canary volume claim, created, bound, and deleted.

### P-15 — Private container registry (declared outcome)

The account's private Amazon ECR, reached only over the VPC's registry endpoints, holding all platform images under the `ctera/*` namespace; the installation host's own identity can create those repositories and push to them, and the cluster nodes pull natively with their built-in credential provider. Its host name is stated by the build in the infrastructure facts (P-19) — the answers file never carries it. Proven at the **cluster readiness checks** by a live canary push (which creates the first repository) and a canary pod pull.

### P-16 — Secrets vault and its access identity (declared outcome)

AWS Secrets Manager, reached only over the VPC's Secrets Manager endpoint, holding the platform's own generated credentials under the installation's own name prefix (`<prefix>-platform/ctera-*`, so several installations can share one account and region) — never your directory credentials — with the platform's secrets operator holding read, write and delete access to exactly those names through its own IAM role, federated to its Kubernetes service account and usable only from inside the VPC. The region the store is reached in, the name prefix and the role's ARN are stated by the build in the infrastructure facts (P-19) — the answers file never carries them. Proven at the **cluster readiness checks** by a live write-then-read canary, and re-proven at the **platform readiness checks** (the platform's secret store must still report Ready).

### P-17 — Search storage and its network path (declared outcome)

**Two S3 buckets** — the search cluster's remote store, `<prefix>-opensearch-remote-store-<account>`, and the platform backup bucket, `<prefix>-backup-<region>-<account>` — created by the infrastructure build and reached over the VPC's S3 gateway endpoint. The build owns the buckets, their names, their configuration and every access grant. The remote store carries no bucket policy. The backup bucket is versioned and carries exactly one bucket policy, a deny: no identity other than the provisioner role (P-06) and the platform admins role (P-03) can permanently delete a backup version, suspend versioning, change the retention rules, change that policy or delete the bucket. The policy grants nothing; every grant is a build-owned identity policy pinned to the gateway endpoint, so any credential is inert outside the VPC. No identity inside the cluster can create, configure or delete these two buckets.

The search cluster's own storage access is a grant on the **node roles of the two search node groups** — the search engine's storage plugin cannot use a pod identity, so this is the one non-pod identity in the platform. It is bounded three ways: only search pods schedule on those tainted groups, only those groups expose the node identity to pods, and the grant names the two buckets exactly.

Proven at the **platform readiness checks** (the bucket names, account, region and endpoint id resolve and agree) and by an in-cluster round-trip at **platform verification** — write, read, delete, from where the platform runs.

### P-34 — Upload vending identity for the tenants store (declared outcome)

**Two IAM roles** for the platform's **upload vending service** — the component that answers your CTERA Portal and vends the short-lived storage credentials the Portal uploads a tenant's input files with. The **service's own role** is bound to the service's Kubernetes service account (`system:serviceaccount:portal-auth:portal-auth-service`) by an EKS Pod Identity association the build creates, and its whole permission is to assume the second role with a session tag. The **vending role** trusts only the first and holds read, write, list and multipart-upload permission — **no delete** — on the tenant input buckets, `<tenant>-fs-input-<region>-<account>`, with the bucket resolved through the session's tenant tag: the service tags every session with the tenant it verified, so a vended credential reaches that tenant's bucket and no other, and the service additionally caps each session to one bucket and the upload prefix. Neither role holds a standing storage credential — a compromise of the service's pod yields the right to mint tenant-tagged upload sessions, never a key. Both ARNs are stated by the build in the infrastructure facts (P-19); the answers file never carries them.

Proven at the **platform readiness checks** (both ARNs resolve from the facts and have the shape of role ARNs) and end to end by the **first vended upload** into a tenant's input bucket during tenant activation.

### P-19 — Infrastructure facts on the installation host (declared outcome)

An **installation host** (a small Graviton instance, Amazon Linux 2023), with no public address, no inbound rule at all, and no data volume — reached only through the AWS Systems Manager channel, with a per-session key minted from the engineer's own sign-in — arrives with the infrastructure facts file at `/etc/ctera/workload-identities.json` (names and ARNs only, never credentials — the registry host, every role, the bucket names, the account, the region, the network ranges) placed by the build; alongside the platform **VPC** with its node, endpoint and installation-host subnets and the endpoints from P-33's list; and the site's **bundle store**, the S3 bucket `<prefix>-platform-bundle-<account>`, through which every release reaches the host: the engineer's laptop mirrors the release into it under the operators role, and the host takes each release from it with its own read-only identity when the release is delivered, after checking it. The host is disposable — a replacement host is filled again by its provisioning step, nothing is lost. `kubectl` matching the cluster's version (P-30) is placed on the host by the installation tooling's provisioning step, fetched from the bundle store with the host's own identity. Proven at the **host provisioning gate** (the facts present, the bundle store readable as the host), the **cluster readiness checks** (file well-formed, the bundle store's facts consistent with its naming) and the **platform readiness checks** (every fact the delivery needs resolves).

The build also declares one DNS outcome that is **never your obligation**: the administrative hostname (P-22) resolves from inside the cluster to the platform's own gateway, through a rewrite the installation applies to the cluster's DNS — the sign-on flow dials the platform's issuer at that name from inside. Where your own DNS already answers the name inside the VPC, that answer is equally valid. Proven at the **platform readiness checks**, which ask the cluster's DNS directly, so a lost rewrite is caught at the next delivery's checks rather than as an unexplained sign-in failure.

### P-18 — Standing access after the build (declared outcome)

Every grant below is scoped to a resource **the build itself creates or names**, inside the `<prefix>-platform-` naming range. Nothing in this table reaches an existing bucket, secret, or account-level right of yours. No identity here can create or grant IAM rights, and **no standing credential file exists anywhere** — every access is either a workload's own federated role, an instance's own role usable only from inside the VPC, or a person's own AWS sign-in assuming one of *your* roles (P-03).

| Identity | Holds | Scope | Proven at |
|---|---|---|---|
| Platform secrets operator (IAM role, federated to its service account) | Read, write and delete secrets | `<prefix>-platform/ctera-*` secrets (this installation's only), through the VPC's Secrets Manager endpoint only | Cluster readiness (live write + read test); re-proven at platform readiness |
| Platform provisioning controller (IAM role, federated) | Create, delete and configure **buckets** only inside the three tenant bucket name shapes, each carrying this account's id (`<tenant>-fs-input-<region>-<account>`, `<tenant>-flink-state-<account>`, `<tenant>-extended-data-<region>-<account>`) — explicitly denied bucket policies, ACLs and public-access changes; **no object access** | The tenant buckets, through the S3 gateway endpoint only | Platform verification (in-cluster round-trip) |
| Platform provisioning controller, package manager (second IAM role, federated) | Pull images only | The `ctera/*` repositories | Platform verification |
| Storage driver (IAM role, federated) | Create and attach volumes | This cluster's volumes (the AWS-managed EBS CSI policy) | Cluster readiness (live volume test) |
| Node autoscaler (IAM role, federated) | Read node groups; scale only groups tagged as this cluster's own | This cluster's node groups | Installation (live scale-up test) |
| Search node groups (two node roles) | Read and write objects | The two platform buckets exactly, through the S3 gateway endpoint only | Platform readiness (group boundary) and platform verification (round-trip) |
| Tenant data, tenant backup (two IAM roles, federated to fixed service-account names in **any** namespace of this cluster) | Read, write and delete objects | **Every** tenant bucket — the platform does not separate tenants from each other in storage; a tenant's workloads are bound to the roles by a service-account annotation the platform writes, never by a cloud change. The backup role additionally writes and prunes the platform backup bucket. Nothing wears either role until tenants are created | Tenant activation |
| Upload vending service (IAM role, Pod Identity association to its service account) | Assume the vending role, tagging each session with the verified tenant — nothing else | The vending role only | Platform readiness (facts); first vended upload |
| Vending role (IAM role, trusting only the service's role) | Read, write, list and multipart-upload objects; **no delete** | The tenant input buckets, `<tenant>-fs-input-<region>-<account>`, each session bound to the tenant it is tagged with | First vended upload |
| Claude on Amazon Bedrock site role — *only with `bedrock = true`* (IAM role, federated to the two AI services' fixed service-account names in **any** namespace of this cluster) | Invoke models only: `bedrock:InvokeModel` and `bedrock:InvokeModelWithResponseStream` | The approved inference profiles, and the models behind them only when called through those profiles; **no data** of any kind. No service account is annotated with it: each tenant's AI services assume it with their own token, so every tenant on the site draws on the account's one Bedrock quota | Handover validation (the role's call to each approved profile) |
| Installation host (instance role) | Create `ctera/*` repositories and push to them; read the bundle store; the Systems Manager agent's managed policy | The platform's repositories; the bundle store, read only, through the S3 gateway endpoint only | Host provisioning gate (bundle store read); cluster readiness (live test push) |
| Cluster nodes (node roles) | Pull images | The account's registry | Cluster readiness (live test pod) |
| Platform admins (your role, P-03) | Cluster administration — **install and maintenance windows only** (an EKS access entry with the cluster-admin access policy) | This cluster | Cluster readiness; platform readiness also proves no leftover standing credential exists |
| Everyday operators (your role, P-03) | Read-only **excluding all secrets**, plus three narrow write scopes operations needs: reaching the internal git service, managing the platform's deployment objects, and starting a tenant's own verification or acceptance run in that tenant's namespace, or the platform's own read-only OpenSearch verification in the namespace dedicated to it — an admission policy the installation applies with that grant refuses every other workload there, so resetting or wiping a tenant stays with the platform admins. Kubernetes RBAC bound to the group name its access entry injects; no cloud cluster policy | This cluster | Platform readiness, run as a real operator — including explicit negative probes that secret access is denied; tenant readiness proves every other workload in a tenant's namespace and in the verification namespace is refused |
| Maintenance (your role, P-03) | Scoped writes, plus the day-to-day reads — Kubernetes RBAC bound to its access-entry group name | Writes: the platform's own namespaces in this cluster, nothing cluster-wide. Reads: what the day-to-day role reads (cluster state, never a secret) | Maintenance readiness — proven in both directions: the role can do its job, and cannot do more |

The platform readiness checks prove this table as real people assuming your real roles; the maintenance readiness checks prove it as the maintenance tier itself — a session scoped down to that tier, no maintenance person needed — and what a tier must **not** reach is probed as explicitly as what it must.

---

## 7. Cluster network egress

The cluster's network has **no route to the internet**: no internet gateway, no NAT to the internet (a dual-network site, P-38, has private NAT gateways toward your own network only), and every AWS service the platform needs reached over an endpoint inside the VPC. Exactly one destination has no private form — your identity provider — and how the cluster reaches it is a declared property of the site, chosen at build time. Your network team confirms any firewall your organization inserts in that path honors it.

### P-20 — The cluster reaches the identity provider

**Required when sign-on uses your identity provider.** One destination: **your identity provider's issuer** (the `issuer` URL of the connector in your customer configuration), on port 443, reached by the platform's sign-on service inside the cluster. A cloud identity provider such as Microsoft Entra is reachable only over the public internet — it has no private endpoint — and an on-premises provider only over your private network. Without a connector nothing needs this path: sign-on runs on the platform's own password database.

**Added after install.** A site installed with password sign-on adds the route, and then the identity provider, later: the route as the infrastructure states it (on the reference build, `cteraops configure-tf`, the build re-applied, and the installation host replaced with `cteraops up --only provision-bastion`), then `cteraops sso apply`, which refuses while the route is still none.

**Also required when a tenant runs Content Services.** Its sign-in service reaches **the Content Services sign-in issuer** you declare in the customer configuration (`contentServices.signIn.issuer`) over the **same declared route**, the proxy included. A site that adds the declaration later re-runs the readiness checks with it, before its first Content Services tenant.

How the cluster reaches the identity provider is a choice recorded at infrastructure build time, in one of four ways — see [Appendix A.9](#a9--identity-provider-route-p-20):

1. **No route** — the default. Sign-on uses the platform's password database, and a connector declared in the customer configuration is refused at the readiness checks with that reason. The environment stays strictly zero-egress.
2. **Through your forward proxy.** You name an HTTPS proxy the node subnets can reach; the sign-on service uses it for the identity provider and nothing else. Nothing public is added to the VPC.
3. **Through a route your network provides.** Your network already routes the node subnets to the identity provider (a transit gateway attachment, VPN or Direct Connect to a network with that reach). The build creates nothing.
4. **Through a door the build creates**: an internet gateway, one small public subnet holding a NAT gateway, and routes in the node route tables for **the identity provider's published sign-in address ranges only** — for Microsoft Entra, the handful of prefixes behind the sign-in address of the Entra your organization signs in with (commercial Entra, or Entra Government for GCC High tenants — a separate answer, independent of whether the AWS account is GovCloud), not the far wider service tag that spans all of Entra; for any other identity provider, the address ranges you supply as a build input (for Okta, the published ranges of your organization's Okta cell). No default route exists, so nothing else becomes reachable. Entra's ranges ship with the build as a reviewable file and are refreshed with it; ranges you supply you keep current with your provider's published list. Choosing or switching to this door **changes the provisioner's fence** (P-06): re-apply the provisioner with admin credentials before the environment apply that builds the door. This door is not available with a VPC you bring (P-33).

**On a dual-network site (P-38) the choice is one of two.** With no identity provider, the answer is `none` and the platform signs in with its own password database, as on any site. With one, the cluster reaches it through the private NAT gateways and your Transit Gateway, recorded as the route your network provides, and you see three source addresses, the NAT addresses. The other two routes, a forward proxy and the build-created door, are not offered there. An identity provider inside your network is covered by the ranges pods may reach. A cloud identity provider's public ranges are added to those ranges by one more answer of the interview: none, Microsoft Entra's shipped sign-in ranges, or the ranges you give; your network carries that traffic onward and brings the replies back.

In every case the platform's own cluster-side rule is the same single policy on the sign-on service; the routing you declare is the bound.

**Verified.** The **cluster readiness checks** fetch the identity provider's discovery document from inside the cluster, through the proxy when one is named — live, for the connector's issuer and, when declared, the Content Services sign-in issuer — and refuse a connector or a Content Services sign-in under "no route" with the remedy named. The platform's later verification repeats the reachability probe, so a moved address range or a changed proxy is caught between deliveries, not at the next sign-in.

**Where a miss surfaces.** At the readiness gate. If somehow skipped, the first administrator sign-in through the identity provider fails.

**Worked example.** [Appendix A.9](#a9--identity-provider-route-p-20).

> **AWS GovCloud (US):** the build-created door is narrowed to the Entra your organization signs in with — commercial Entra (most US government tenants outside GCC High) or Entra Government (GCC High) — whichever the build input names (A.8); a GovCloud account does not imply Entra Government. With another identity provider the door is narrowed to the ranges you supply.

---

### P-38 — Transit Gateway for a dual-network site — *Conditional* ⚠

*Applies only where the build creates the VPC with two ranges (`network_layout = "dual"`): your network cannot give the site a large range it can route, and reaches the site through a Transit Gateway. A build-created VPC with one range, and a VPC you bring (P-33), need none of this.*

**Required.** A dual-network site has a **small range your network knows** and a **large range it never sees**, in one VPC. The routable range is a /26 your network routes to the site; per availability zone it holds the load balancer, one private NAT gateway and the Transit Gateway attachment. The internal range (`100.64.0.0/16` unless you choose another) holds the nodes, the pods, the private endpoints and the installation host, and is never announced. Your part, in order:

| When | What |
|---|---|
| Before the interview | A /26 your network will route to the site, across three availability zones, from a private range (`10.0.0.0/8`, `172.16.0.0/12` or `192.168.0.0/16`). The ranges of the users and the Portal servers that must reach the platform. Your Transit Gateway's id |
| Before the build | The gateway exists, in a different AWS account than the site, and is shared with the site's account; the share is accepted there. The build refuses a gateway that the site's own account owns |
| Before the build | The gateway already routes to the networks of the ranges allowed in and of every Portal: a VPN or Direct Connect attachment on the gateway itself for an on-premises network, a VPC attachment for another AWS network. A VPN on a virtual private gateway does not count: a Transit Gateway cannot route through it |
| As soon as the interview has run | Your firewall admits, inbound, TCP 443 from the ranges allowed in (your users, your administrators, the Portal's servers) to the three load balancer addresses |
| As soon as the interview has run | Your firewall admits, outbound, TCP 443 from the three NAT addresses to the identity provider, to every Portal and DirectIO host, and to the AI service. For any public range pods may reach, your network carries it onward and brings replies back to the /26 |
| As soon as the interview has run | DNS records for both hostnames, each pointing at the three load balancer addresses (P-23) |
| After the first apply | Accept the site's attachment, unless the gateway accepts by itself. Keep route propagation off for it. Add one static route for the /26 to the attachment. Then tell the installer to apply again |

The three load balancer addresses and the three NAT addresses are fixed when the interview is answered: its summary prints them. The firewall rules and the DNS records therefore do not wait for the build.

**The build is two applies, with your acceptance between them.** AWS refuses a route to your Transit Gateway until the site's attachment is accepted. The first apply builds everything except those routes and ends by naming the waiting attachment. You accept the attachment and add the static route. The installer then applies again, and the second apply adds the routes to your gateway and nothing else. A gateway that accepts attachments by itself still needs the second apply. Nothing is asked of your gateway's settings.

**To know.**

- Hosts inside `10.100.0.0/16` or `172.20.0.0/16` may be unreachable from the platform: the cluster keeps one of the two for its own services.
- The first apply ends without the routes to your gateway because the attachment waits for your acceptance: that is expected, and the build's output names the attachment. The installation comes after the second apply. If the identity-provider check fails then, look at the static route and at your firewall.
- The build asks nothing on your gateway itself: it creates one attachment to the gateway you name and holds no right on the gateway, its route tables, associations or propagations.
- If your IAM team will not grant the build the right to create the Transit Gateway service's helper role, create the role `AWSServiceRoleForVPCTransitGateway` once, before the build.

**Why.** The platform's own calls must arrive from addresses your network knows, and users must reach an address your network routes; the internal range gives the cluster room without taking any of your address space. The three NAT addresses are the only sources your network ever sees from the platform.

**Verified.** By the checks every site already runs, which fail on exactly the missing piece: the **cluster readiness checks** test the connection to the identity provider and to the AI endpoint from inside the cluster, through the NAT gateways and your Transit Gateway, and fail until the attachment is accepted, the static route exists and your firewall admits the NAT addresses; the **administrative-plane verification** resolves both hostnames from the engineer's machine and fails until they answer at the load balancer addresses. The shape of the inputs is refused at the build's **planning step**. Your gateway's own route tables are your confirmation: the installation never reads them.

**Worked example.** [Appendix A.21](#a21--transit-gateway-for-a-dual-network-site-p-38).

---

## 8. Exposure and surroundings

How your users and administrators reach the platform, and the equipment of yours it touches.

### P-22 — Two permanent platform hostnames

**Required.** Two DNS names are chosen: the **administrative host** (platform administration) and the **user host** (the product). They must be distinct names, may point at the same address, and are **permanent**: the administrative hostname is embedded in the sign-on client's callback address (P-01) and in the TLS certificate (P-24), so it must be final before either is created.

**Verified.** Presence and form are checked at the **platform readiness checks**. The names' permanence is enforced by reality: changing one after installation means redoing the registration and certificate.

**Where a miss surfaces.** A hostname changed after P-01 was registered surfaces at **first sign-in** as a redirect mismatch.

### P-23 — DNS records where your users resolve names

**Required.** DNS records for both hostnames exist **in the DNS your users actually use**, pointing at your chosen exposure (your load balancer, or your chosen access path). On a dual-network site (P-38), and in a VPC you bring with pinned load balancer addresses (P-33), that is **one address record per load balancer address for each hostname** (three on a dual-network site; one to three in a VPC you bring, one per load balancer subnet): the load balancer's own name is a public AWS name your network may not resolve. The platform never resolves its own names from inside — these records exist purely for your users' browsers; inside the cluster the platform answers its own administrative hostname (Section 6, P-19).

**Verified.** The **administrative-plane verification** checks it, from the engineer's machine through your network path: both hostnames, resolved by your DNS, must each reach their own platform endpoint. A run through the installation host's tunnel reports it not verified, never passed. Other network segments are proven at **first sign-in** from each of them (office DNS can differ from datacenter DNS — check every segment your users sit in).

**Worked example.** [Appendix A.10](#a10--dns-records-and-exposure-p-23).

### P-24 — TLS certificate for both hostnames

**Required.** One TLS certificate covering **both** hostnames as subject alternative names — one certificate that lists both, or a wildcard for their parent domain (the platform accepts either; two separate certificates are not supported) — in PEM format, **the leaf first and then every intermediate in one file**, with its private key, and with at least 30 days of validity remaining at handover. **The CA bundle always comes with it, a public authority included**: it holds the self-signed **root** that anchors the chain (the intermediates travel in the certificate file, not in the bundle). The platform's own components trust the platform's bundle plus this one, never the system trust store, so without the root the sign-on address, Dashboards, the workflows server and the gateway's own gate cannot trust the gateway, and every login fails after an otherwise clean install. The installer checks the pair before it downloads anything (`cteraops cert prepare` builds both files from what the authority sent). The user-host name has a second, server-side client: **your CTERA Portal** calls it to launch users into Insight and to fetch upload credentials, and the Portal's Java runtime validates the certificate with its **default trust store** — there is no custom-CA setting on that side. The user-host certificate must therefore chain to an authority the Portal's JVM already trusts: a public CA, or an internal CA that is already installed in the Portal's Java trust store.

Issuance lead time typically makes this the longest-lead item in this document.

**Verified.** Four times: the files themselves at **handover validation** (format, names, validity window, key match); the chain as actually served, checked against your CA bundle, at **administrative-plane verification**; your users' browsers at **first sign-in**; and the Portal's Java trust by the **Portal's own connection test** when the Insight settings are saved (a certificate its JVM does not trust fails that save).

**You provide.** Certificate and private key — entered when the installer asks for them at the start of the install, as the path of each PEM file or the PEM pasted; the CA bundle — in the answers file (`sso.caBundle`).

**Worked example.** [Appendix A.11](#a11--tls-certificate-p-24).

### P-25 — Load balancer rules — *Conditional*

*Applies where a load balancer fronts the platform hostnames — the infrastructure build's own (`lb_exposure = nlb`, a passthrough by construction) or yours (`target-group`). No load balancer at all is equally valid.*

**Required.** One of two shapes. **Passthrough:** the balancer forwards the client's TLS connection untouched (a layer-4 / TCP pass-through), so the platform terminates TLS itself. **Or re-encrypt**, with three rules: the balancer opens a new **HTTPS** connection toward the platform (the platform serves nothing in plain HTTP), it **sends the requested hostname as SNI** on that connection (the platform selects its administrative or user endpoint by SNI, and a connection without it is refused), and it **passes the `Host` header through unchanged**.

**Verified.** At **first sign-in** through your network path: violations surface there as redirect and certificate failures that nothing on the platform side can explain — the cause sits in equipment only you can see. The **administrative-plane verification** checks it, from the engineer's machine through your network path: both hostnames, resolved by your DNS and sent through the balancer, must each reach their own platform endpoint with the hostname unchanged and a certificate chain that verifies. A run through the installation host's tunnel reports it not verified, never passed. Where the balancer registers the platform's gateway in an AWS target group, the **platform readiness checks** also read that target group's health and report each gateway pod the balancer does not reach, with AWS's reason.

**Worked example.** [Appendix A.12](#a12--load-balancer-rules-p-25).

### P-27 — Mail relay — *Conditional* ⚠

*Applies where your agreement includes tenant activation by mail.*

**Required.** An SMTP relay is available, and its connection details (host, port, credentials where required) are handed over with the answers file. Tenant activation sends each new tenant a sign-in invitation by mail.

**Verified.** By your confirmation. Proven at **first use**: the first activation mail either sends, or silently has nowhere to go — proving a relay works means sending real mail to your users, which is not our tooling's call to make.

### P-28 — AI endpoint and key — *Conditional* ⚠

*The endpoint applies where your agreement includes AI features through an AI endpoint; its Bedrock variant applies where your site offers its tenants Claude on Amazon Bedrock, in place of the endpoint or beside it. The key is required on every site for now, unless the site offers Claude on Amazon Bedrock and a tenant names only Bedrock models:* the tenant software cannot start its AI services on the AI endpoint without `ctera-ai-api-key` in your secret manager until a coming release lets it run without AI. The installer stops when no `aiApiKey` is entered at the start of the install and your secret manager does not already hold the key (on a first installation, as soon as it has connected your secret manager), and adding a tenant is refused while the key is missing. On a site that offers Bedrock, the key may be skipped when the installer asks for it: the installer goes on without the key, and adding a tenant without it is refused only when one of its model lists calls the AI endpoint, as the default models do.

*On a dual-network site (P-38):* the AI endpoint's route is one of two answers. `none` is a site with no AI features. With the route through your network, the public AI endpoint's address ranges are added to the ranges pods may reach, unless the site offers Claude on Amazon Bedrock; your network carries that traffic onward. Your own AI service inside your network needs nothing more: it is inside those ranges already.

**Required.** The AI endpoint is recorded in the answers file (`ai.endpoint`, an https URL — `https://api.anthropic.com` for the public API) and its access key (`aiApiKey`) is entered when the installer asks for it at the start of the install. One key serves every tenant on the site; the installer copies it into your secret manager at handover validation (as `<prefix>-platform/ctera-ai-api-key`), and rotation happens there — never by re-running the installer. The platform does not ship a model; it calls the endpoint you provide. How the cluster reaches the endpoint is a choice recorded at infrastructure build time, in the same four ways as the identity provider's route (P-20, [Appendix A.9](#a9--identity-provider-route-p-20)): no route (an endpoint declared in the answers file is then refused at the readiness checks), through your forward proxy, through a route your network provides — the production shape, reaching your own AI service — or through the build-created door, which for the public API is narrowed to Anthropic's published inbound range (`160.79.104.0/23`) and shares the identity-provider door's NAT gateway.

**The Bedrock variant: Claude on Amazon Bedrock.** Your site may offer its tenants' AI services Claude on Amazon Bedrock, in your own AWS account. It is a build input (`bedrock = true`, A.8), available in `eu-*` and `us-*` regions, AWS GovCloud (US) included — the tenants' AI services call the `eu.`, `us.` and `us-gov.` inference profiles — and the platform's side of it is a declared outcome of the build: one site role, `<prefix>-platform-bedrock`, which the two AI services of every tenant assume with their own service-account token and which may only call the approved models, and only from inside the VPC (P-18); the private `bedrock-runtime` endpoint, so the calls stay inside the VPC and need no internet door (with a VPC you bring, your network provides it, P-33); and the infrastructure facts that name the role and its approved models to the installation. The approved models are system inference profiles of the region's geography, by default Claude Sonnet 5.5 and Claude Haiku 5.5 (`eu.` profiles in `eu-*` regions, `us-gov.` profiles in AWS GovCloud (US) regions, `us.` profiles in the other `us-*` regions); Opus is left out on purpose, because its output counts ten times against the account's quota. In AWS GovCloud (US) the `bedrock-runtime` endpoint, the one the platform calls, serves Claude through the `us-gov.` profiles only — a call by a model's own id fails there, and there is no global profile — and each profile routes between us-gov-west-1 and us-gov-east-1; the build's role and its grants are in the `aws-us-gov` partition (`arn:aws-us-gov:...`) and cover the profiles and the models behind them in both regions. The build's grants are inside the provisioner's fence already: offering Bedrock needs no provisioner re-apply (P-06). Which models a tenant uses is chosen per tenant, in its tenant file; a tenant on the default models keeps calling the AI endpoint and needs the AI key, and a tenant whose models are all Bedrock models needs none.

Three items in your account are yours, because no build can grant them:

- **Model access** to every approved model. The first call to a model in the account creates its AWS Marketplace subscription, so that call comes from a principal allowed `aws-marketplace:Subscribe`, `aws-marketplace:Unsubscribe` and `aws-marketplace:ViewSubscriptions`, with no IP condition; the subscription can take about 15 minutes. Make the call before install day. In AWS GovCloud (US) a call in the GovCloud account enables nothing: model access is enabled in two accounts, in this order. First, in the commercial AWS account your GovCloud account is linked to, one call to each model in us-east-1 or us-west-2 (`us.anthropic.claude-sonnet-5-5`, `us.anthropic.claude-haiku-5-5`), from such a principal of that account, which also needs a valid payment method for AWS Marketplace purchases; the access then takes a few minutes to reach the GovCloud account. Then, in the GovCloud account, a request on the **Model access** page of the Bedrock console in us-gov-west-1, with Anthropic's use-case form, until each model reads **Access granted**. Only then do the calls in the site's region answer (A.20).
- **The data-retention mode `none`** in the site's region, with model invocation logging off: no prompt, and so none of your files' text, is kept.
- **Service control policies and region guardrails** that allow `bedrock:InvokeModel` and `bedrock:InvokeModelWithResponseStream` in **every** region of the profiles' geography — for `eu.`: eu-central-1, eu-north-1, eu-south-1, eu-south-2, eu-west-1 and eu-west-3; for `us.`: us-east-1, us-east-2 and us-west-2; for `us-gov.`: us-gov-west-1 and us-gov-east-1. A profile serves each call from one of those regions, so a policy that denies any one of them breaks the profile.

The account's Bedrock quota is per account, region and model, and every tenant on the site draws on it.

**Verified.** The **cluster readiness checks** reach the endpoint from inside the cluster, through the proxy when one is named, and refuse a declared endpoint under no route; at **handover validation** an HTTPS request to the endpoint is made from a cluster node. Where the site offers Bedrock, the **cluster readiness checks** prove its private route — the region's Bedrock and STS names (`bedrock-runtime.<region>.amazonaws.com`, `sts.<region>.amazonaws.com`) resolve from the installation host to addresses inside the VPC, and a pod reaches the Bedrock endpoint — and **handover validation** proves the site role end to end from a cluster node: a test pod under the chat service's service-account name (`agent-service`) trades its own token for the role's credentials and makes one short call to each approved model. That proves the role's trust and policy, both private routes and the account's model access before any tenant exists; a call that fails stops the installation and names the step that failed, and a test that cannot run is reported as not verified, never as passed. The key itself is proven at **first use** of an AI feature. The retention mode, the invocation logging and the regions your policies allow are your confirmation (Section 11): a call answers whatever the retention mode, and because a profile serves each call from one region, a region your policies deny can pass the handover call and refuse a later one.

**Worked example.** [Appendix A.20](#a20--claude-on-amazon-bedrock-p-28).

### P-35 — The cluster reaches your CTERA Portal — *Conditional*

*Applies where a tenant runs Content Services.*

**Required.** For each Content Services tenant, the cluster reaches **your CTERA Portal** over HTTPS on port 443, without a proxy: the **physical Portal host**, and the **DirectIO host of every virtual portal** whose files the tenant reads. Each host's certificate chains to a public certificate authority, or to your own authority given as the CA bundle of your sign-on configuration (`sso.caBundle`). The Portal is yours: the route is your network's. The traffic arrives from the node subnets on a site with one range, and from the three NAT addresses on a dual-network site (P-38), where the Portal and DirectIO hosts must also be inside the ranges pods may reach: by default that is the private block the /26 is in (`10.0.0.0/8` for a /26 in `10.x`), so a Portal or DirectIO host in another private block needs its range added to the ranges pods may reach. Hosts inside `10.100.0.0/16` or `172.20.0.0/16` may be unreachable: the cluster keeps one of the two for its own services.

**Why.** The tenant's collector reads files and its access-map crawl reads permissions **straight from your Portal** — there is no CTERA service in between.

**Verified.** By your confirmation: the platform holds no Portal host until your ceremony-group member types it (P-37), so nothing can probe the route before the tenant exists. The **tenant's own verification** then reads the services' results.

**Where a miss surfaces.** The collector's failures (TLS or connection errors toward the Portal, files dead-lettered) and an empty access map, both in the tenant's verification report.

**Worked example.** [Appendix A.17](#a17--portal-reach-p-35).

### P-36 — Each Content Services tenant's sign-in application at your identity provider — *Conditional*

*Applies where a tenant runs Content Services.*

**Required.** Your identity administrator registers, **per Content Services tenant**, one application of the **single-page** kind — public, with no secret:

- the **redirect address** `https://<user host>/<tenant>/search/auth/callback` and the **sign-out address** `https://<user host>/<tenant>/search/` (the installer prints both: `tenant portal-keys`, and the apply's refusal before the client id is known);
- the sign-in flow **authorization code with PKCE**, refresh tokens allowed, the scopes `openid profile email offline_access`, and **no API permission**;
- in the **ID token**: the user's SID and the user's group SIDs, under the claim names your customer configuration gives (`contentServices.signIn.claims`);
- your users' browsers reach the provider's sign-in and token addresses, the token address called from the page (CORS);
- its **client id** handed to the operator, who applies it with `--cs-client-id`.

**Why.** Content Services users sign in in the browser, and the tenant's sign-in service decides what each one sees by those SIDs.

**When a part is refused.** Without refresh tokens, an expired sign-in redirects silently to your provider. Without the group claim, the groups come from your Portal (with its group command), else users see only their own folders. Without the user's SID, the user is found through the access map's login entries.

**Verified.** By `cteraops tenant verify-login --cs`: a real user signs in to CS-UI in a browser, and the check reads what the tenant's sign-in service saw — the user, the folders the user may open, where the groups came from.

**Where a miss surfaces.** On your provider's own sign-in page (a wrong redirect address, a refused application), or in the check, which names what was refused.

**Worked example.** [Appendix A.19](#a19--sign-in-application-p-36).

### P-37 — Your Portal's accounts and settings for each Content Services tenant — *Conditional* ⚠

*Applies where a tenant runs Content Services.*

**Required.** Your Portal administrator provides, **per Content Services tenant**:

- **One global administrator account** of the tenant's Portal: a **Read/Write Administrator** whose role includes **Edge Filers management** (a Read Only Administrator cannot read a share's settings). It makes read calls only.
- In **each virtual portal** whose files Content Services reads, the **DirectIO key pair** of a Team Portal user with the **Read Write Administrator** role.
- **After the tenant's first apply**, the **Enterprise Search settings** entered in your Portal from what the installer prints (`tenant portal-keys`): the base URL, the client id and the JWT secret.
- *Optional:* Portal 8.4 or later, whose group command gives the groups of a user whose sign-in token carries none.

**How the values are handed over.** Typed by a member of your ceremony group at hidden prompts (`cteraops tenant secret add`) — **never sent in a file or a message**. They go straight to your secret manager.

**Why.** The access-map crawl and the sign-in service read permissions with the account; the collector reads files with the keys; your Portal's search calls the tenant with the Enterprise Search settings.

**Verified.** By your confirmation. `cteraops tenant secret status` shows each entry's presence and shape (never a value), and the **tenant's own verification** judges the outcome: the entries arrived, the account signs in (the access map), and the keys read files (extraction).

**Where a miss surfaces.** The tenant's apply and verification, naming the missing entry; the access-map crawl's failure (`PORTAL LOGIN FAILED`); the collector's dead-lettered files (`no_portal_credentials`, `portal_unauthorized`); a Portal search that fails.

**Worked example.** [Appendix A.18](#a18--portal-accounts-and-settings-p-37).

---

## 9. Install-day readiness

### P-29 — Engineer's access to the installation host ⚠

**Required.** The installing engineer's own AWS sign-in is trusted by the platform admins role (P-03) before travel, and that role carries its access policy: the Systems Manager session permission pinned to the installation host **and** to the SSH session document, the per-session key push, instance discovery, the cluster's connection facts, the bundle store's write statements, and — admins only — the root file-install channel (a run-command permission and its result read-back; exact action names in the worked example, every use recorded in CloudTrail). Note that **being an account administrator grants none of this** — the tooling assumes the tier role and uses only what that role holds.

**Verified.** By your confirmation. Proven at **arrival**: the engineer's tooling assumes the role and proves each channel permission in seconds on the laptop, naming the missing trust or action; then the **host provisioning gate**'s first check proves the cluster admits the session. A miss here stalls the day at its very first step, with the engineer already on site.

**Worked example.** [Appendix A.13](#a13--engineer-host-access-p-29).

### P-30 — kubectl on the installation host

**Placed by the installation tooling.** The provisioning step installs `kubectl` at the minor version matching the cluster on the installation host — placed in the site's bundle store from the engineer's laptop, fetched by the host with its own identity through the S3 gateway endpoint, checksum-verified — so you install nothing on it. Listed here because the readiness checks still gate on it: version drift after an out-of-band cluster upgrade is caught at the **cluster readiness checks** tool gate, not discovered mid-install.

**Verified.** The **host provisioning gate** proves the bundle store is readable as the host; the **cluster readiness checks** gate on the tool first.

### P-31 — Answers file complete

**Required.** The decisions that shape the install are made and **recorded in the answers file** before install day — not hunted for mid-install: the two hostnames (P-22); the secret manager block (Secrets Manager, and the name of the service account the secrets operator runs as); the forward proxy where the identity-provider route is a proxy (P-20); the AI endpoint where AI features are in scope (P-28); whether the built-in emergency administrator stays enabled; whether sign-on is deliberately deferred (proof-of-concept installs, or a site with no identity-provider route); whether admin-role trust is standing or granted per window (P-04); and the sign-on role mappings (P-02's values). Sensitive material (certificate and key, sign-on secret, AI key) stays out of the answers file: the installer asks for it at the start of the install, and it is checked at handover validation.

What the answers file does **not** carry: the infrastructure mode and the cloud environment — build inputs (P-10), which the installer takes from the release and never from this file — and everything the build decides: the registry host, the region, every role ARN, the bucket names, the account and the network ranges. The build states those in the infrastructure facts (P-19), and the installer refuses an answers file that carries one of them, naming it.

**Verified.** The sign-on block's form at the **cluster readiness checks**, which also check the environment and the region the build declared against the release; the secrets the installer asks for at **handover validation**. The decisions themselves are confirmed in Section 11.

**Worked example.** [Appendix A.15](#a15--answers-file-p-31).

---

## 10. What you hand over

The concrete deliverables, gathered in one place. Each traces to its prerequisite.

| Deliverable | Format | From | For |
|---|---|---|---|
| Client ID, issuer URL | Values | Identity administrator | P-01 |
| Identity provider's address ranges — *conditional: the build-created route with a provider other than Entra* | Values, in the variables file | Identity administrator | P-20 |
| Client secret | Value — entered when the installer asks for it at the start of the install | Identity administrator | P-01 |
| Authorization values and their platform-role mapping | Values, in the answers file | Identity administrator | P-02 |
| Three access role ARNs | Values | IAM administrator | P-03 |
| Confirmation the engineer is trusted by the admins role | Confirmation | IAM administrator | P-03, P-04, P-29 |
| Named expiry-date owner | Name in your operational calendar | You | P-05 |
| Provisioner role ARN (or confirmation the default name was kept) | Value | IAM administrator | P-06 |
| Build input values | Completed variables file + backend file | You + CTERA | P-10 |
| VPC, subnet and endpoint identifiers — *conditional* | Values, in the variables file | Infrastructure team | P-33 |
| The /26, its three subnets, the load balancer and NAT addresses, the Transit Gateway id, the ranges allowed in and the ranges pods may reach — *conditional* | Values, in the variables file | Network team | P-38 |
| Two hostnames | Values | You + network team | P-22 |
| DNS records | Live in your DNS | Network team | P-23 |
| TLS certificate + private key + CA bundle | PEM files — certificate and key entered when the installer asks for them; CA bundle in the answers file | Network team | P-24 |
| Mail relay details — *conditional* | Values, with the answers file | Network team | P-27 |
| AI endpoint — *conditional*; AI key — *required for now, unless every model of the tenant is a Bedrock model* | Values (key entered when the installer asks for it) | You | P-28 |
| Whether the site offers Claude on Amazon Bedrock, and its approved models — *conditional* | Values, in the variables file | You + CTERA | P-10, P-28 |
| Answers file | File | You + CTERA | P-31 |
| Booked build window | Calendar | Infrastructure team | P-08 |

---

## 11. Confirmation record

For the items only you can see (⚠), and the decisions only you can make. Completing this table before install day is the customer-side half of the verification model this document is built on.

| Item | Confirmed by (name) | Date |
|---|---|---|
| P-01 — Sign-on client registered, consented, assignment required | | |
| P-02 — Authorization values defined, assigned, token walkthrough completed | | |
| P-03 — Three access roles created from the reviewed policy, ARNs handed over | | |
| P-05 — Expiry-date owner named and calendared | | |
| P-06 — Provisioner policies and workload boundary reviewed; role created; one project tag value per site; other OIDC providers tagged | | |
| P-09 — Growth quota headroom reviewed | | |
| P-27 — Mail relay available *(if in scope)* | | |
| P-28 — AI endpoint available *(if in scope)* | | |
| P-28 — Claude on Amazon Bedrock: model access created, data-retention mode `none` with invocation logging off, Bedrock allowed in every region of the geography *(if offered)* | | |
| P-29 — Engineer trusted by the admins role; access policy in place | | |
| P-31 — All install decisions recorded in the answers file | | |
| P-35 — Each Content Services tenant's Portal reachable from the cluster *(if in scope)* | | |
| P-36 — Each Content Services tenant's sign-in application registered *(if in scope)* | | |
| P-37 — Each Content Services tenant's Portal account and keys ready *(if in scope)* | | |
| P-38 — Dual-network site: the /26 routed to the attachment by one static route, propagation off; the attachment accepted; the ranges allowed in admitted to the three load balancer addresses; the three NAT addresses admitted; DNS at the three load balancer addresses *(if in scope)* | | |

---

## Appendix A — Worked examples (AWS)

*Each example is referenced from its prerequisite above. Commands are ready to adapt — replace the angle-bracket values with yours. ARNs are written `arn:<partition>:`: replace `<partition>` with `aws`, or with `aws-us-gov` in AWS GovCloud (US).*

### A.1 — Sign-on client registration (P-01)

Step-by-step in the Entra admin center:

1. **App registrations → New registration.** Name it for the platform (e.g. `ctera-insight-sso`); supported account types: **Accounts in this organizational directory only** (single tenant).
2. **Redirect URI:** platform **Web**, value `https://<admin-host>/dex/callback` — exactly this path, on the final administrative hostname (P-22) of this AWS site.
3. **Certificates & secrets → New client secret.** Copy the **Value** column immediately (it is shown once). Maximum lifetime 24 months — record the expiry with the P-05 owner.
4. **API permissions:** grant admin consent for the requested sign-in permissions. If your policy will not consent the session-renewal permission (`offline_access`), record that decision in the answers file instead of leaving the request pending — a pending request fails every sign-in.
5. **Enterprise application → Properties → Assignment required: Yes** — only people you explicitly assign can authenticate at all.

Values to hand over (Section 10): Application (client) ID · Directory (tenant) ID · the secret Value.

**In Okta** the registration is an OIDC web application with the authorization-code and refresh-token grants, the same redirect URI, and assignment limited to the two platform groups (A.2). The step-by-step is the **Okta configuration guide** that ships with the release. Values to hand over: the client ID, the issuer URL of the custom authorization server (A.2), the secret.

The registration is used only once the cluster has a route to Entra (P-20). A site built with "no route" keeps the registration for later and signs on with the platform's password database until the route exists.

### A.2 — Authorization values and assignment, with token walkthrough (P-02)

The platform reads each administrator's authorization from the `roles` claim of their sign-in token. In Entra, that claim is populated by **app roles** on the sign-on application:

1. **App roles → Create app role**, twice. Display names are free text; the **Value** field is what arrives in the token and what your answers file maps. Choose values to your own naming standard — `platform-admin` and `platform-viewer` are the defaults, and using them makes the answers-file mapping an identity mapping. Allowed member types: **Users/Groups**.
2. **Enterprise application → Users and groups → Add assignment.** Assign the security groups (or individual users) who hold each value. Three Entra rules matter here, and all three fail silently — the person signs in fine and can do nothing:
   - Only **security groups** can be assigned; a mail-enabled distribution list cannot.
   - Only **direct** members of an assigned group receive the role; nested groups receive nothing.
   - Group assignment requires an Entra ID **P1/P2** license; on the free tier, assign users individually.
3. **Token walkthrough — do this once, before install day.** Temporarily add `https://jwt.ms` as a redirect URI (Web platform) and enable ID tokens for it; sign in as one of your assigned administrators via a browser to the authorize URL for your tenant and client; jwt.ms decodes the token in the page. Confirm the `roles` claim carries your chosen value. Then **remove the temporary redirect URI and the ID-token setting** — jwt.ms is a test tool, not a production endpoint.
4. Record the mapping in the answers file (P-31): which of your values is the platform administrator, which is the viewer.

**In Okta** the values are two groups (`platform-admin` and `platform-viewer` by default) assigned to the application, and a claim named `roles` on a **custom authorization server** — ID token, always, value type Groups, filtered to those two groups only. A custom authorization server needs Okta API Access Management; the organization authorization server cannot carry the claim, because it adds groups only when a `groups` scope is requested, which the platform never does. The server's access policy allows the application the authorization-code grant. The server's Token Preview takes the place of the jwt.ms walkthrough: the ID token shows `roles` with your value and `preferred_username` with the person's email. The steps are in the **Okta configuration guide**.

### A.3 — Access roles (P-03, P-04)

The full walkthrough for your IAM administrator — trust policies, the access policy, hardening, and troubleshooting — is the **AWS IAM configuration guide** that ships with the release. The recipe, in short:

**Trust policy** (same shape for all three roles; list every principal that holds the tier — an SSO permission-set role or an IAM user, never an assumed-role session ARN, which dies with the session):

```bash
cat > tier-trust.json <<'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "AWS": ["arn:<partition>:iam::<account>:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_<permission-set>_<id>"] },
    "Action": "sts:AssumeRole"
  }]
}
EOF

aws iam create-role --role-name <prefix>-tier-admins    --assume-role-policy-document file://tier-trust.json
aws iam create-role --role-name <prefix>-tier-operators --assume-role-policy-document file://tier-trust.json
aws iam create-role --role-name <prefix>-tier-ceremony  --assume-role-policy-document file://tier-trust.json
```

Find your permission-set role ARNs with `aws iam list-roles --path-prefix /aws-reserved/sso.amazonaws.com/ --query "Roles[].Arn"`.

**Access policy** — the operators' and maintenance roles' surface; admins carry the same plus the root file-install channel. The two S3 statements name the bundle store, `<prefix>-platform-bundle-<account>`, a name known before anything is built, so every role carries them from creation and nothing is attached after the apply:

```bash
cat > operator-access.json <<'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["eks:DescribeCluster", "ec2:DescribeInstances",
                 "ssm:StartSession", "ec2-instance-connect:SendSSHPublicKey",
                 "elasticloadbalancing:DescribeTargetGroups",
                 "elasticloadbalancing:DescribeTargetHealth"],
      "Resource": "*"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:ListBucket"],
      "Resource": "arn:<partition>:s3:::<prefix>-platform-bundle-<account>"
    },
    {
      "Effect": "Allow",
      "Action": ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"],
      "Resource": "arn:<partition>:s3:::<prefix>-platform-bundle-<account>/*"
    }
  ]
}
EOF
aws iam put-role-policy --role-name <prefix>-tier-operators --policy-name platform-operator-access --policy-document file://operator-access.json
aws iam put-role-policy --role-name <prefix>-tier-ceremony  --policy-name platform-operator-access --policy-document file://operator-access.json
```

For `<prefix>-tier-admins`, add `ssm:SendCommand` and `ssm:GetCommandInvocation` to the first statement's action list (the root channel: one submits, the other reads the result; both are required) and attach the result the same way. Hardening where operators and admins are different people: scope `ssm:StartSession` to the installation host's instance **and** the `AWS-StartSSHSession` document — the document pin is what keeps the plain Systems Manager shell, which lands as a privileged system user, out of non-admin hands.

Notes:
- Role names are yours; keep them outside the `<prefix>-platform-` naming range (P-03).
- Widening access later is adding a principal to a trust policy — an IAM-only change, effective at the person's next session, no rebuild.
- A small site may hand the same role ARN for all three inputs; the maintenance and operator boundaries are then not in effect, and the readiness reports state so.
- Trust arrangements for the admins role (P-04): standing, or granted before each install/upgrade/repair window and removed after.
- No Kubernetes permission appears anywhere above. Cluster authority is granted by the build: the admins role receives an EKS access entry with the cluster-admin access policy at cluster scope (the one cloud-level cluster grant), and the operators and maintenance roles receive access entries that inject only a Kubernetes group name — their rights are Kubernetes RBAC the installation applies.

### A.4 — The provisioner role: the delegated corner (P-06)

The platform Terraform's `bootstrap-provisioner` directory holds exactly five policy files and a README:

| File | What it is |
|---|---|
| `provisioner-policy-infra.json.tftpl` | What the role may **build**: tag-fenced EC2 (create only with the project tag, mutate only what carries it), with one recorded carve-out that no tag can fence: security-group rules, which carry no tags at authorization and are pinned to the account and region instead; KMS keys it created; the cluster's log group |
| `provisioner-policy-delegation.json.tftpl` | What the role may **keep**: the cluster; the state bucket, the bundle store and the two platform data buckets by exact name (P-06 states what each grant covers) |
| `provisioner-policy-iam.json.tftpl` | What the role may **delegate**: IAM roles, policies and instance profiles named `<prefix>-platform-*` only, a role only when it carries the workload boundary, and only the site's own policies and six named AWS-managed policies attached to it; passing those roles to three services only (EKS, EC2, and EKS Pod Identity for the one association of P-34); the cluster's OIDC provider, tag-fenced (create only with the project tag, change and delete only what carries it); the service-linked-role creation the first EKS cluster in an account needs (note below) |
| `permissions-boundary.json.tftpl` | The role's ceiling: the same ranges, plus explicit denies on IAM user and access-key creation, boundary changes, any boundary on a new role other than the workload boundary, changes to the role's own policies, boundaries and trust, OIDC providers outside the project tag, organization and account-level settings |
| `workload-boundary.json.tftpl` | The ceiling of **every role the provisioner creates**: the site's compute, load balancing and keys in its region, its own cluster, its container registry path, its secrets, its buckets, its own site roles to assume, and calls to any Amazon Bedrock model (the Bedrock site role's own policy names the approved ones) — and no IAM write. Whatever policy a site role is given, it can do no more |

**What a dual-network site (P-38) adds to the reviewed policies** — the same five files; the statements render only for such a site. In the build policy: creating the Transit Gateway attachment (born with the project tag), the private NAT gateways and the address lists; the VPC's second range, the attachment and the routes on resources that carry the project tag; and one statement that names your one Transit Gateway by its id, in whichever account owns it, for creating that attachment. In the delegation policy: one more service name, `transitgateway.amazonaws.com`, in the helper-role list (the first attachment in an account makes AWS create `AWSServiceRoleForVPCTransitGateway`). **Never asked, on any site:** creating, changing or deleting a gateway; its route tables, associations and propagations; accepting or rejecting an attachment; accepting a share.

These files are simultaneously the documents your reviewers read and the exact bytes applied — the apply renders them with the partition and account of the applying credentials and the prefix and region from the variables file, and creates the role. Nothing is copied or substituted by hand. Review them in that directory; do not work from copies.

Apply once, with admin credentials, from the variables file the answers-file interview wrote:

```bash
cd bootstrap-provisioner
terraform init
terraform apply -var-file=../terraform.tfvars
terraform output provisioner_role_arn      # equals the variables file's default already
```

The role's name is deterministic — `<prefix>-platform-provisioner` — and the variables file already names exactly that ARN, so nothing needs copying. By default the role trusts the identity that applied it, resolved to its durable form (an SSO session is traced back to its underlying permission-set role); to delegate the provisioner to a pipeline identity instead, set `assume_principal_arns`.

**The fence is written stricter than proven, deliberately.** If an apply is refused by IAM, that is the fence working: the denial names the one missing action, and the fix is a narrow, recorded one-action addition to the policy in that directory — the README keeps the evidence log of every such relaxation — never a broad grant. Send the full `AccessDenied` message to CTERA.

**Re-apply** the same command, with admin credentials, in the four situations of P-06: when the region changes, when the identity-provider route (P-20) or the AI-endpoint route (P-28) becomes the build-created door, when the network layout changes between one range and two (P-38), and when a new release of the platform Terraform changes these policy files. Re-apply it before the environment apply that needs the change.

**The project tag and your other OIDC providers.** Every fence that works by tag — the infrastructure's and the OIDC provider's — recognizes the site by `tags.project` in the variables file (A.8). Keep the default only when the site is alone in the account; otherwise give each site its own value before its first build. Then give each OIDC provider in the account that is not a platform site's its own project tag, so no site's provisioner can bring it inside its fence:

```bash
aws iam list-open-id-connect-providers
aws iam list-open-id-connect-provider-tags --open-id-connect-provider-arn <arn>
aws iam tag-open-id-connect-provider --open-id-connect-provider-arn <arn> --tags Key=project,Value=<its own value>
```

**Service-linked roles.** The first EKS cluster and the first node group ever created in an account each auto-create an AWS service-linked role (`AWSServiceRoleForAmazonEKS`, `AWSServiceRoleForAmazonEKSNodegroup`) using the caller's permission. The IAM policy grants `iam:CreateServiceLinkedRole` conditioned to exactly those two service names — template roles AWS authors, which the caller can neither shape nor extend. If your review prefers even that out of the provisioner's hands, pre-create both once with admin credentials and drop the statement:

```bash
aws iam create-service-linked-role --aws-service-name eks.amazonaws.com
aws iam create-service-linked-role --aws-service-name eks-nodegroup.amazonaws.com
```

An account that has ever run an EKS cluster already has them.

### A.5 — Terraform state access (P-07)

The second apply, as the provisioner. Sign in as an identity the provisioner role trusts — the identity that applied A.4, or a principal listed in `assume_principal_arns` — and run Terraform from that sign-in: the variables file names the role, and Terraform assumes it itself. Do not assume the role in your shell or profile first: the role does not trust itself, so the assumption Terraform makes from it is refused.

```bash
cd ../bootstrap-state
terraform init
terraform apply -var-file=../terraform.tfvars
```

It creates `<prefix>-platform-tfstate-<account>`: versioned (30 days of non-current versions), encrypted, public access blocked, TLS-only. The state bucket stays reachable over its public endpoint on purpose — the runner sits outside the VPC. Then the environment, from the same sign-in:

```bash
cd ..
terraform init -backend-config=backend.hcl      # authored beside the variables file
terraform apply -var-file=terraform.tfvars
```

`backend.hcl` names the bucket, the region and the provisioner role, so Terraform reads and writes the state as the provisioner, exactly as it builds the resources. Your sign-in needs no S3 permission of its own on the state bucket — being trusted by the provisioner role is enough. Whenever the answers-file interview rewrites `backend.hcl`, initialize again with `terraform init -reconfigure -backend-config=backend.hcl`; the state stays where it is.

If the init is refused assuming the role: your sign-in is not one the provisioner role trusts, or the shell already runs as the provisioner. If it is refused on the state bucket: the folder was initialized with an earlier `backend.hcl` (Terraform keeps the settings of the last init and never rereads the file, so it still reaches the state as your own sign-in — initialize again with `-reconfigure` as above), or the bucket was created under a different prefix or account than `backend.hcl` names. On PowerShell, quote every `-flag=value` argument.

### A.6 — Runner workstation (P-08)

Checklist for the machine (or pipeline agent) that applies the build:

```bash
terraform version                                   # 1.12 or later
aws --version                                       # aws-cli/2.x
aws sts get-caller-identity --query Account         # the account the answers file names
```

Network egress required: the AWS API endpoints for the region and IAM, and the Terraform provider registry (`registry.terraform.io` and its release hosts). A workstation behind a TLS-inspecting proxy needs the proxy's CA trusted by both tools. Every root's plan fails hard when the credentials belong to an account other than the one the answers file names — the wrong-console mistake is a two-second plan failure, with both account numbers in the message.

And the non-technical half: the apply is booked with your infrastructure team as a change-managed step, dated before install day.

> **AWS GovCloud (US):** sign in with a GovCloud profile; nothing else on the runner changes.

### A.7 — Quota headroom (P-09)

The platform's four groups all draw on one EC2 quota — **Running On-Demand Standard (A, C, D, H, I, M, R, T, Z) instances**, counted in vCPUs per region:

```bash
aws service-quotas get-service-quota --service-code ec2 --quota-code L-1216C47A --region <region>
```

The groups, with the platform's standard sizing:

| Group | Instance type (standard / GovCloud) | Count at install → maximum | vCPUs at install → maximum |
|---|---|---|---|
| opensearch-master | `t4g.medium` | 3 → 3 | 6 → 6 |
| opensearch-data | `i8g.2xlarge` / `i8ge.2xlarge` | 3 → 6 | 24 → 48 |
| application | `m7g.xlarge` | 1 → 14 | 4 → 56 |
| flink | `i8g.large` / `i8ge.large` | 0 → 5 | 0 → 10 |
| **Total** | | | **34 → 120** |

Headroom rule: the regional quota must exceed current consumption (yours plus the platform's) by the maximum, which CTERA states with the build inputs if your sizing differs. Increases: Service Quotas → request, with hours-to-days turnaround.

S3 buckets: the platform uses two data buckets, the bundle store and the state bucket, plus three per tenant. Read the account's quota rather than assuming it:

```bash
aws service-quotas get-service-quota --service-code s3 --quota-code L-DC2B2D3D
```

### A.8 — Build inputs (P-10)

The values your team supplies to the build, annotated (the answers-file interview asks each one and writes the variables file; accepting a default leaves the platform's standard value in force):

| Input | What it is | Decided with |
|---|---|---|
| Name prefix | Short lowercase string carried by every resource name | CTERA |
| AWS account | The 12-digit account id; every apply refuses to run against any other account | You |
| Region and cloud environment | The region, and `public` or `usgovernment` — a `us-gov-*` region requires `usgovernment`, every other region `public`; the partition is derived from the pair, never configured | You |
| Provisioner role ARN | Defaults to `<prefix>-platform-provisioner` in your account (A.4); type over it only if your IAM team named the role differently | IAM administrator |
| Project tag | `tags.project` in the variables file, default `ctera-platform`; the interview does not ask it. Set your own value by hand when another site shares the account (A.4) | IAM administrator |
| Three access role ARNs | From P-03 / A.3 | IAM administrator |
| Node instance types | Per-group types (A.7 lists the standard ones per environment) | CTERA |
| Network | A choice of three: a VPC the build creates with one range (default); one it creates with two ranges (a dual-network site, P-38); or a VPC you bring — then the identifiers in A.16. A created one-range VPC takes the address range `10.100.0.0/16` unless you choose another: the interview asks the VPC range and its node, endpoint and bastion subnets, and checks that they lie inside the range and do not overlap. Choose a range that no network the VPC will be connected to already uses | Your network team |
| Network, two ranges | The routable range (a /26 from a private range — `10.0.0.0/8`, `172.16.0.0/12` or `192.168.0.0/16` — or a larger range the interview takes the first /26 from; a range that is not private is refused, and such a site takes one range) — your network team; its three /28 subnets, the three load balancer addresses and the three NAT addresses (each has a default) — your network team; the internal range and its node, endpoint and bastion subnets (defaults for `100.64.0.0/16`) — CTERA with your network team; the Transit Gateway id — your network team; the ranges allowed to reach the load balancer — your network and Portal teams; the ranges pods may start connections to (default: the whole private block the /26 is in) and the identity provider's public ranges — your network and identity teams. Worked address plan below | Your network team |
| Identity-provider route | One of the four routes in A.9; the NAT subnet block for the build-created door; with that door, which Entra your organization signs in with (commercial, or Entra Government for GCC High) or, for any other identity provider, its address ranges | Your network team |
| Claude on Amazon Bedrock | Whether the site offers it (`bedrock`, default no; `eu-*` and `us-*` regions, AWS GovCloud (US) included) and, optionally, the inference profiles its site role may call (`bedrock_inference_profile_ids`; empty means Claude Sonnet 5.5 and Claude Haiku 5.5 of the region's geography) — A.20 | You + CTERA |
| Kubernetes version | From the release's supported set | CTERA |
| Installation host instance type | Defaults to a small Graviton instance | CTERA |

> **AWS GovCloud (US):** nothing extra — the installation host's image is found under Amazon's own publisher in either partition.

**The address plan of a dual-network site**, worked for a routable range of `10.20.30.0/26` and the default internal range (every allocation is an answer with this default):

| What | Zone a | Zone b | Zone c |
|---|---|---|---|
| Routable subnet | `10.20.30.0/28` | `10.20.30.16/28` | `10.20.30.32/28` |
| Load balancer address | `10.20.30.4` | `10.20.30.20` | `10.20.30.36` |
| NAT address | `10.20.30.5` | `10.20.30.21` | `10.20.30.37` |
| Transit Gateway attachment address | chosen by AWS | chosen by AWS | chosen by AWS |
| Node subnet | `100.64.0.0/18` | `100.64.64.0/18` | `100.64.128.0/18` |
| Endpoint subnet | `100.64.192.0/26` | `100.64.192.64/26` | `100.64.192.128/26` |
| Installation-host subnet | `100.64.193.0/24` | | |

The fourth /28, `10.20.30.48/28`, is spare. In each /28, AWS keeps the first four addresses and the last one.

### A.9 — Identity-provider route (P-20)

The build asks which route the cluster has to your identity provider, and records the answer in the variables file and in the infrastructure's facts, so the installation's checks know what to expect. On a dual-network site (P-38) the question has two answers: `none`, for a site that signs in with its own password database, or the route your network provides, through the private NAT gateways and your Transit Gateway. With that route the interview also asks which public ranges of the identity provider to add.

| Route | What you provide | What the build does |
|---|---|---|
| No route (default) | Nothing | Nothing — sign-on uses the platform's password database; a declared connector is refused at the readiness checks |
| Forward proxy | The proxy's URL (`http://host:port` or `https://host:port`), reachable from the node subnets, allowlisted for the identity provider's hostname | Nothing in the VPC; the platform's sign-on service is pointed at it (`network.egressProxy` in your answers file) |
| Your network's route | A route from the node subnets to the identity provider through your transit gateway, VPN or Direct Connect | Nothing |
| The build's narrowed door | Nothing but a small unused address block inside the VPC (a /28) for the NAT subnet | An internet gateway, one public subnet with a NAT gateway, a managed prefix list of the identity provider's published sign-in ranges (for Microsoft Entra, the Microsoft 365 endpoints entry for the sign-in address of the Entra your organization uses — commercial or Government, a build input of its own — a handful of prefixes; for any other identity provider, the address ranges you supply), and routes in the node route tables for those ranges only. No default route exists, so nothing else becomes reachable. Entra's ranges ship with the build as a reviewable file and are refreshed with it; ranges you supply you keep current |

Whatever sits in the path must permit port 443 to the identity provider's issuer hostname. Two consequences of the build-created door: it changes the provisioner's fence, so the provisioner is re-applied with admin credentials before the environment apply that builds it (A.4); and it is not available with a VPC you bring (P-33) — your network provides the route there.

One property of dropped-vs-rejected traffic worth configuring deliberately: a proxy or firewall that silently **drops** the sign-in path produces a slow, opaque failure. If your equipment offers reject-with-reset, prefer it.

**The AI endpoint (P-28) is asked the same question**, separately: the build records its route in the same four ways, and under the build-created door adds a second prefix list — Anthropic's published inbound range for `api.anthropic.com` — with its own routes to the same NAT gateway; each door narrows only its own addresses. The production shape is a route your network provides to your own AI service. The same re-apply rule holds: either route becoming the build-created door changes the provisioner's fence. Claude on Amazon Bedrock (A.20) is not asked this question: it needs no door, because its route is the private endpoint the build creates with it.

### A.10 — DNS records and exposure (P-23)

Two records, wherever your users resolve names (your corporate DNS, not the VPC's):

```
ctera-admin.example.com.  IN  A  <address of your chosen exposure>
ctera.example.com.          IN  A  <address of your chosen exposure>
```

- Both names may point at the same address; a CNAME to your load balancer's name is equally valid.
- "Your chosen exposure" is whatever fronts the platform for browsers and your CTERA Portal. The infrastructure build offers three, chosen before install day (`lb_exposure` in the infrastructure inputs):
  - **`nlb`** — the build creates an internal network load balancer (in the node subnets on a site with one range; in the three routable subnets, at its pinned addresses, on a dual-network site; in the subnets you name in a VPC you bring) that passes TLS straight through to the platform (P-25's passthrough shape): the platform serves your P-24 certificate itself, and every application is routed by the platform. It is open only to the ranges you list (`lb_ingress_cidrs`: your users' networks and the Portal's servers). Point both records at its DNS name (the build's output `lb_dns_name`), as an alias or a CNAME. Where its addresses are pinned (a dual-network site always; a VPC you bring with `lb_private_ips`), point each hostname at those addresses instead (the build's output `lb_private_ips`): one address record per address, three on a dual-network site.
  - **`target-group`** — your own load balancer (P-25): you name its target group and the security group it sends from; the platform keeps its gateway registered in that target group. The target group is IP type, protocol TCP, port 10443 (the gateway pods' own port — the platform registers the pods, not a node), and its health check is HTTPS on the traffic port, path `/healthz`, expecting 200 (the platform answers it on a listener that needs no hostname, with your P-24 certificate). Your balancer passes TLS straight through (P-25's passthrough shape): an AWS load balancer that terminates TLS, an Application Load Balancer or a Network Load Balancer with a TLS target group, sends no hostname to its targets, so the platform could not tell its two hostnames apart.
  - **`none`** — no load balancer and no address for these records: the platform is reached only through the installation host's tunnel.
- Verify from a real user segment, not the datacenter: `nslookup ctera-admin.example.com` from an office machine. Split-horizon DNS setups need the records in **every** horizon your users sit in.
- Inside the VPC nothing is required of you: the platform resolves its own administrative hostname from inside the cluster (Section 6). If your VPC's own DNS already answers the name there, that answer is used as-is.

### A.11 — TLS certificate (P-24)

Request from your PKI (or public CA): one server certificate with **both** hostnames as subject alternative names, key usage TLS server authentication. Deliverables, all PEM:

- `certificate.pem` — the leaf certificate, then **every intermediate** after it, in one file (this is what the gateway serves)
- `key.pem` — its private key, unencrypted
- `ca-bundle.pem` — the self-signed **root** that anchors the chain, and only that (the answers file's `sso.caBundle`); needed even when a public authority issued the certificate

`cteraops cert prepare --from <the files the authority sent>` builds `tls.crt` and `ca-bundle.pem` from a zip, a folder, loose files or a `.pfx`, and runs the checks below plus the installer's own.

Self-checks before handover:

```bash
openssl x509 -in certificate.pem -noout -text | grep -A1 "Subject Alternative Name"
openssl x509 -in certificate.pem -noout -enddate          # ≥ 30 days out
openssl verify -CAfile ca-bundle.pem -untrusted <(sed -n '/END CERTIFICATE/,$p' certificate.pem | tail -n +2) certificate.pem      # leaf, through the intermediates, to the root
openssl x509 -noout -modulus -in certificate.pem | openssl md5
openssl rsa  -noout -modulus -in key.pem        | openssl md5   # same hash = key matches
```

The checks are bash (on Windows, run them in Git Bash or WSL). For a certificate issued directly by the root, with no intermediate, drop `-untrusted <(...)` from the verify line.

Handover validation repeats these checks automatically and fails under 30 days of validity (warns under 60).

### A.12 — Load balancer rules (P-25)

Two shapes, in your balancer's terms. Pick one.

**Passthrough (recommended where the balancer allows it).** A TCP / layer-4 listener on 443 that forwards the connection as it arrived: the browser's TLS session, and the hostname it asked for, reach the platform untouched, and the platform serves your P-24 certificate itself. Nothing to configure at the balancer beyond the listener and the pool.

**Re-encrypt.** Three rules:

1. **Backend protocol HTTPS:** the pool toward the platform terminates TLS at your balancer *and* opens a new TLS connection to the platform. A backend of plain HTTP fails — the platform serves no plaintext listener.
2. **Backend SNI = the requested hostname:** the new connection carries the hostname the browser asked for as its SNI (often a "server name" / "SNI" setting on the backend TLS profile, set from the request's host). The platform picks its administrative or user endpoint by SNI; a connection with no SNI, or a fixed one, reaches the wrong endpoint or none. Some balancers cannot do this (an AWS Application Load Balancer never sends SNI to its targets) — use passthrough with those.
3. **Host header passthrough:** the `Host` the browser sent is the `Host` the platform receives. Disable any host-rewrite/"override backend host" feature for these two names — the platform routes and issues sign-on redirects by hostname, and a rewritten host breaks both in ways that surface only at sign-in.

Health probes: where your balancer reaches the platform through a service address, HTTPS against the user host on 443, expecting the platform's certificate (your P-24 certificate), not a balancer-local one. Where it registers the platform's gateway pods directly (an AWS target group — the build's own network load balancer, or yours with `lb_exposure = target-group`), the pods' traffic port is 10443 and the health check is HTTPS on that traffic port, path `/healthz`, expecting 200. A health check carries no hostname, so the platform answers it on a separate listener that names none, with the same certificate and on the same port users reach; it answers only `/healthz`. Your security group needs to reach the pods on 10443 only.

### A.13 — Engineer host access (P-29)

Two things, both in the IAM administrator's hands (A.3):

1. The engineer's own principal — their SSO permission-set role, or their IAM user — appears in the **trust policy** of `<prefix>-tier-admins` (and of the operators and maintenance roles where they hold those tiers too).
2. The role carries the **access policy**: `ssm:StartSession` (the shell channel; hardened to the host's instance and the `AWS-StartSSHSession` document), `ec2-instance-connect:SendSSHPublicKey` (the 60-second per-session key), `ec2:DescribeInstances` (the tooling finds the host by its tag), `eks:DescribeCluster` (the cluster's connection facts), `elasticloadbalancing:DescribeTargetGroups` with `elasticloadbalancing:DescribeTargetHealth` (verification reads which platform gateway pods the load balancer reaches, where the platform is exposed through one), the two bundle-store statements, and — admins only — `ssm:SendCommand` with `ssm:GetCommandInvocation` (the root channel for the one-time host setup; every invocation is recorded in CloudTrail).

Self-check from the engineer's laptop, signed in as themselves:

```bash
aws sts assume-role --role-arn arn:<partition>:iam::<account>:role/<prefix>-tier-admins --role-session-name check --query AssumedRoleUser.Arn
```

A refusal means the trust policy does not name the principal yet — add the underlying role, never the session ARN. There is no inbound port on the installation host, no standing key, and no root shell: each session's SSH credential is a key push valid for sixty seconds, minted from the engineer's own sign-in, and root-requiring work travels the run-command channel only. Account administrator rights substitute for **none** of this: the tooling acts as the tier role, and only what that role holds applies.

### A.14 — Reserved

*(kubectl on the installation host is placed by the installation tooling's provisioning step from the site's bundle store — see P-30. The customer-provided-infrastructure edition of this document carries the walkthrough.)*

### A.15 — Answers file (P-31)

The answers file is `customer-config.yaml` in the site folder. A new site's `cteraops init` writes it from your answers, after the infrastructure questions: the hostnames, the forward proxy when a route is a proxy, the AI endpoint and the sign-on connector's issuer and client ID when their routes are in scope, the role mappings, whether you supply your own certificate (and the CA bundle that signed it, certificates only), and, when the site has a route to its identity provider, whether it runs Content Services tenants. It fills the fixed parts itself: the version, the `ctera` repository prefix, the secret manager block and the emergency administrator (on). Extra password-database users and session expiry are added to the file by hand. What the file holds:

- **Hostnames** — the administrative and user hostnames (P-22).
- **Registry** — the fixed `ctera` repository prefix only. The registry host (`<account>.dkr.ecr.<region>.amazonaws.com`) is not typed here — it arrives through the infrastructure's facts.
- **Secret manager** — the Secrets Manager block, naming the service account the secrets operator runs as. The region, the name prefix and the operator's role ARN are not typed here — they arrive through the infrastructure's facts.
- **Forward proxy** — `network.egressProxy`, only when the identity-provider route is a proxy (P-20).
- **Sign-on block** — the connector's non-secret settings (issuer URL, client ID, and the claims settings `email: preferred_username`, `groups: roles`, `emailVerified: none`, the same for every identity provider) and the **role mappings**: which of your P-02 authorization values holds the platform administrator role (at least one subject required) and which the viewer. Omit the connector entirely on a site with no identity-provider route — the checks refuse one.
- **Decisions** — emergency administrator on/off; sign-on deferred or active; standing vs per-window admin trust; mail relay and AI endpoint details where in scope.

The secrets never belong in the main form. At the start of the install the installer asks the engineer for the ones the answers file calls for and the platform's own secret manager does not hold yet: the client secret (P-01), when sign-on through an identity provider is configured; the TLS certificate and its private key (P-24), when you bring the certificate — the path of each PEM file, or the PEM pasted; the AI key (P-28), which may be skipped only on a site that offers Claude on Amazon Bedrock. They are typed or pasted without echo and never written to a file: they go from the installer's memory straight to the installation's first step on the installation host. They are checked once, at handover validation, and stored only in the platform's own secret manager. A re-run on an installed site asks only for what the secret manager does not hold; a held secret stays in use, and it is changed in the secret manager, never by entering it again. For a run where nobody can answer (no terminal, a script), the engineer names a secrets file instead, `cteraops up --sensitive-intake-file <path>` — supported, not recommended: the secrets sit on disk in plain text, so the file is deleted after the install. The CA bundle (P-24) is part of the answers file (`sso.caBundle`).

An absent sign-on block is valid for proof-of-concept installs and for sites with no route to an identity provider: the platform then runs with the built-in emergency administrator as the only sign-in, and that state is named in every readiness report.

Claude on Amazon Bedrock has no answers-file entry: it is a build input (A.8), and the build states its site role to the installation in the infrastructure facts.

The cloud environment is a build input, and the region and every other value the build decides are infrastructure facts: none of them is typed here (P-31).

> **AWS GovCloud (US):** nothing differs in the answers file; `usgovernment` is a build input (A.8).

### A.16 — Bring-your-own VPC (P-33)

What the build reads from your VPC, and hands you back as its inputs:

| Input | What it is |
|---|---|
| `vpc_id` | Your VPC; DNS resolution and DNS hostnames enabled |
| `byo_node_subnet_ids` | The node subnets, one per availability zone (three) |
| `byo_endpoint_subnet_ids` | The subnets your interface endpoints live in |
| `byo_bastion_subnet_id` | The installation host's subnet |
| `byo_s3_gateway_endpoint_id` | Your S3 gateway endpoint (`vpce-…`) — every storage grant is pinned to it |
| `byo_secretsmanager_endpoint_id` | Your Secrets Manager interface endpoint (`vpce-…`) — the secrets grant is pinned to it |
| `byo_endpoint_subnet_cidr` | The CIDR covering the endpoint subnets — the platform's pod-level egress rules name it |
| `byo_lb_subnet_ids` *(optional)* | The subnets our load balancer is placed in, at most one per availability zone; empty means the node subnets |
| `lb_private_ips` *(optional)* | One address per such subnet, in the same order; empty means AWS picks |

The properties those subnets must have:

- **No route out.** The route tables of the node, endpoint and installation-host subnets carry the local route, the S3 gateway endpoint's prefix list, and — only where your identity-provider route is your own — the route to your identity provider. A route to the Portal and DirectIO hosts, and to your AI service, is the same kind of exception, each your own. No internet gateway or NAT default route.
- **A VPC with two ranges:** the node, endpoint and installation-host subnets are all in the same range. That range is what the platform treats as "the network".
- **Where the load balancer sits in other subnets than the nodes:** those subnets route replies to every allowed ingress range, and your network routes the load balancer's addresses to them.
- **Interface endpoints, private DNS enabled:** `sts`, `ecr.api`, `ecr.dkr`, `eks`, `eks-auth`, `ec2`, `secretsmanager`, `ssm`, `ssmmessages`, `ec2messages`, `autoscaling`. Their security group admits HTTPS from the VPC's address space.
- **Gateway endpoint:** `s3`, associated with every route table above.
- **Where the platform is exposed through a load balancer** (`lb_exposure` `nlb` or `target-group`): one more interface endpoint, `elasticloadbalancing` — the platform registers its gateway in the load balancer's target group through it.
- **Where the site offers Claude on Amazon Bedrock** (`bedrock = true`): one more interface endpoint, `bedrock-runtime`, private DNS on — the tenants' AI services call Bedrock through it, with the site role's credentials from the `sts` endpoint (A.20).

Self-checks, from a host in the node subnet: `curl -m 5 https://example.com` times out; `aws sts get-caller-identity` answers (the STS endpoint's private name resolves to a VPC address); `nslookup <account>.dkr.ecr.<region>.amazonaws.com` answers a VPC address. The host provisioning gate and the readiness checks repeat these live on install day.

### A.17 — Portal reach (P-35)

Your Portal lives inside your network; the cluster reaches it like any private destination of the VPC — through the route your network already provides to that address (a transit gateway attachment, VPN or Direct Connect), never through the identity provider's door or a proxy. Permit TCP 443 from the node subnets (on a dual-network site: from the three NAT addresses) to the physical Portal host and to every virtual portal's DirectIO host.

The certificate each host presents must chain to a public certificate authority, or to your own authority — give its CA certificate as `sso.caBundle` in the answers file, and the platform trusts it for the Portal too.

Self-check, from a machine in the cluster's node subnets, for each host:

```bash
curl -sv https://<portal host>/ -o /dev/null
```

The output shows the connection and the certificate chain; the chain must end at a public authority or at the one in your CA bundle.

### A.18 — Portal accounts and settings (P-37)

In your Portal's global administration:

1. **The admin account.** *Administrators* → add an administrator for the tenant, with a role of **Read/Write Administrator** that includes **Edge Filers management**. Keep its username and password for the ceremony below.
2. **A DirectIO key pair per virtual portal.** In each virtual portal Content Services reads: *Users* → a Team Portal user with the **Read Write Administrator** role → *Access keys* → create a key pair (access key id and secret access key).

Then a member of your ceremony group types them, at hidden prompts, from the installation laptop:

```bash
cteraops tenant secret add --name <tenant> --portal-admin
cteraops tenant secret add --name <tenant> --directio <virtual portal>   # once per virtual portal
cteraops tenant secret status --name <tenant>                            # presence and shape, never a value
```

3. **After the tenant's first apply**, the ceremony-group member prints the tenant's settings for your Portal admin:

```bash
cteraops tenant portal-keys --name <tenant>
```

Its *Enterprise Search* block gives the **base URL**, the **client id** and the **JWT secret**; your Portal admin enters them in the Portal's *Enterprise Search* settings, then clears the screen.

### A.19 — Sign-in application (P-36)

**Microsoft Entra.** *App registrations* → *New registration* for the tenant; platform **Single-page application** with the redirect address `https://<user host>/<tenant>/search/auth/callback` and the front-channel sign-out address `https://<user host>/<tenant>/search/`. *Token configuration*: add the optional ID-token claim `onprem_sid`, and the groups claim as **On Premises Group Security Identifier** for the ID token. No API permission beyond the default sign-in. Hand the application's client id to the operator.

**AD FS 2019 or later.** An application group with a **native (public) client** and the redirect address; PKCE as AD FS 2019 offers it; CORS enabled for the user host's origin:

```powershell
Set-AdfsResponseHeaders -EnableCORS $true -CORSTrustedOrigins https://<user host>
```

Then claim rules that issue the user's SID and the group SIDs under the claim names your customer configuration gives (`contentServices.signIn.claims`).

Once the tenant is applied and its Portal connected, the operator proves it:

```bash
cteraops tenant verify-login --cs --name <tenant>
```

### A.20 — Claude on Amazon Bedrock (P-28)

**The build input**, in the variables file (the answers-file interview writes it from a flag, `cteraops configure-tf --bedrock` or `cteraops init --bedrock`, and asks it only when neither the flag nor an earlier answer gives it; `--bedrock-profile <id>`, repeatable, names other profiles of the region's geography):

```hcl
bedrock = true
# bedrock_inference_profile_ids = ["eu.anthropic.claude-sonnet-5-5", "eu.anthropic.claude-haiku-5-5"]   # the default in an eu-* region
# bedrock_inference_profile_ids = ["us-gov.anthropic.claude-sonnet-5-5", "us-gov.anthropic.claude-haiku-5-5"]   # the default in AWS GovCloud (US)
```

A profile of another geography is refused before the build: `us.` in a GovCloud region, `us-gov.` outside GovCloud.

**What the build creates**, for your security review — none of it is yours to build:

| Part | What it is |
|---|---|
| The site role, `<prefix>-platform-bedrock` | Trust: the cluster's OpenID Connect provider (P-13), `sts:AssumeRoleWithWebIdentity`, audience `sts.amazonaws.com`, subjects `system:serviceaccount:*:agent-service` and `system:serviceaccount:*:autonomous-reports-agent` — the chat service and the reports agent, in any namespace, so a tenant uses it with no cloud change. No service account is annotated with it: each pod assumes it with its own token, in a session named after the service and the tenant's namespace, so CloudTrail names the tenant of every call; the reports agent keeps the tenant-data role on its account (P-18) |
| Its one policy, `bedrock-invoke` | `bedrock:InvokeModel` and `bedrock:InvokeModelWithResponseStream` on the approved inference profiles, and on the foundation models behind them, in any region, only when the call comes through one of those profiles (the condition key `bedrock:InferenceProfileArn`). Nothing else: the role reaches no bucket, no secret and no other service |
| The route | The `bedrock-runtime` interface endpoint, private DNS on, beside the `sts` endpoint the platform already uses; a VPC you bring carries it instead (A.16) |

**Your account's side**, before install day:

1. **Model access — the first call.** From a principal allowed to invoke the models and allowed `aws-marketplace:Subscribe`, `aws-marketplace:Unsubscribe` and `aws-marketplace:ViewSubscriptions`, with no `aws:SourceIp` condition on any of them, call each approved model once in the site's region:

   ```bash
   aws bedrock-runtime converse --region <region> \
     --model-id eu.anthropic.claude-haiku-5-5 \
     --messages '[{"role":"user","content":[{"text":"ping"}]}]' \
     --inference-config maxTokens=8
   ```

   Repeat with `eu.anthropic.claude-sonnet-5-5` (`us.` profiles in a `us-*` region). The first call creates the model's AWS Marketplace subscription for the account; the subscription can take about 15 minutes, so repeat the call until it answers.

   **In AWS GovCloud (US)** a call in the GovCloud account enables nothing. Model access is enabled in two accounts, in this order:

   - **The commercial AWS account your GovCloud account is linked to.** That account needs a valid payment method for AWS Marketplace purchases. From a principal of that account with the same permissions, call each model once in us-east-1 or us-west-2, through its `us.` profile: the command above with `--region us-east-1` and `--model-id us.anthropic.claude-haiku-5-5`, then `us.anthropic.claude-sonnet-5-5`. The access then takes a few minutes to reach the GovCloud account.
   - **The GovCloud account.** As a principal allowed to request model access (AWS recommends the `AmazonBedrockFullAccess` policy for it), open the Bedrock console in us-gov-west-1; under **Bedrock configurations** choose **Model access**, then **Modify model access**. Select the approved models (review each one's license agreement) and choose **Next**; for the Anthropic models choose **Submit use case details**, fill out the form and choose **Submit form**; review the terms and choose **Submit**. Wait until each model reads **Access granted**.

   Only then do calls in the GovCloud account answer. Make them as the check: the command above in the site's region (`--region us-gov-west-1` or `us-gov-east-1`) with `--model-id us-gov.anthropic.claude-haiku-5-5`, then `us-gov.anthropic.claude-sonnet-5-5`.

2. **Retention mode `none`, invocation logging off.** The region's Bedrock data-retention mode (the Bedrock API's `data-retention` setting, `https://bedrock.<region>.amazonaws.com/data-retention`) is `none`, so AWS keeps no prompt; where your organization manages service control policies, the condition key `bedrock:DataRetentionMode` pins it. Model invocation logging is off — the region has no logging configuration:

   ```bash
   aws bedrock get-model-invocation-logging-configuration --region <region>      # answers no loggingConfig
   aws bedrock delete-model-invocation-logging-configuration --region <region>   # turns it off
   ```

3. **Every region of the geography allowed.** Each service control policy or region guardrail leaves `bedrock:InvokeModel` and `bedrock:InvokeModelWithResponseStream` allowed in every region that serves the profiles:

   | Profiles | Regions that serve them |
   |---|---|
   | `eu.` | eu-central-1, eu-north-1, eu-south-1, eu-south-2, eu-west-1, eu-west-3 |
   | `us.` | us-east-1, us-east-2, us-west-2 |
   | `us-gov.` | us-gov-west-1, us-gov-east-1 |

   How your organization expresses that is its own; whatever the shape, the two actions must reach every region of the table, not only the site's.

The Bedrock quota is per account, region and model, and every tenant on the site shares it with every other caller in the account; read it before many tenants name Bedrock:

```bash
aws service-quotas list-service-quotas --service-code bedrock --region <region>
```

**Turning it on for an installed site**, or changing its approved models, is a re-apply of the environment with the changed input; the installing engineer then re-provisions the installation host and re-runs the installation's bootstrap, whose readiness checks and handover validation prove the route and the role before any tenant names Bedrock.

---

### A.21 — Transit Gateway for a dual-network site (P-38)

Your steps, in order, each on your side. Steps 3 and 4 can start as soon as the interview has run; steps 5 to 8 follow the first apply.

**1. Share the gateway.** Your Transit Gateway is in a different AWS account than the site, always: share it with the site's account through AWS Resource Access Manager, and accept the share in the site's account.

**2. Give its id** to the interview (`tgw-...`), with the /26, the ranges allowed in and the ranges pods may reach (A.8).

**3. As soon as the interview has run, open your firewall, in both directions.** The interview's summary prints the three load balancer addresses and the three NAT addresses (for the worked plan of A.8: `10.20.30.4`, `10.20.30.20`, `10.20.30.36` and `10.20.30.5`, `10.20.30.21`, `10.20.30.37`). They are fixed by the answers, so this step does not wait for the build; the build's outputs `lb_private_ips` and `nat_private_ips` state the same addresses afterwards.

- **Inbound:** TCP 443 from the ranges allowed in (your users, your administrators, the Portal's servers) to the three load balancer addresses.
- **Outbound:** TCP 443 from the three NAT addresses to the identity provider, to every Portal and DirectIO host, and to the AI service.

**4. At the same time, create the DNS records** (P-23, A.10): both hostnames, each at the three load balancer addresses.

**5. After the first apply, accept the attachment**, unless your gateway accepts shared attachments by itself. The first apply ends without the routes to your gateway and its output `transit_gateway_next_step` names the waiting attachment; the id is also the build's output `transit_gateway_attachment_id`:

```bash
aws ec2 accept-transit-gateway-vpc-attachment --transit-gateway-attachment-id <tgw-attach-id>
```

**6. Switch propagation off for it**, on every route table of the gateway that propagates it:

```bash
aws ec2 get-transit-gateway-attachment-propagations --transit-gateway-attachment-id <tgw-attach-id>
aws ec2 disable-transit-gateway-route-table-propagation --transit-gateway-route-table-id <tgw-rtb-id> --transit-gateway-attachment-id <tgw-attach-id>
```

**7. Add the static route for the /26** to the attachment, in the route table your users' networks, your Portal and your identity provider's path use:

```bash
aws ec2 create-transit-gateway-route --transit-gateway-route-table-id <tgw-rtb-id> --destination-cidr-block 10.20.30.0/26 --transit-gateway-attachment-id <tgw-attach-id>
```

**8. Tell the installer to apply again.** The second apply adds the routes to your gateway and nothing else; the installation follows it.

**Self-checks**, after the second apply. From a host in your network, `curl -v https://<a platform hostname>/` answers, at one of the three load balancer addresses. In your flow logs, the platform's traffic arrives from the three NAT addresses only.

---

## Appendix B — Verification stage reference

What each stage covers, and the report it leaves behind. Reports are plain files on the installation host (or the engineer's laptop); your team can read every one of them.

| Stage | Report | Covers |
|---|---|---|
| Infrastructure build | Your Terraform runs' own output | P-03 (ARNs bound), P-06, P-07, P-08, P-10, P-33 (completeness) |
| Arrival connection | The tooling's own first-step output | P-03 (role assumable), P-29 |
| Host provisioning gate | Provisioning log | P-19 (facts, bundle store read), P-29 (cluster admits the session), P-30, P-33 (no internet route) |
| Readiness checks — cluster | Readiness report (cluster stage) | P-03 (admins role), P-04, P-10 (environment, region), P-11–P-16, P-19, P-20, P-28 (the route to the endpoint; Bedrock's private endpoint), P-30, P-31 (form), P-33 (endpoints, live), P-38 (the identity-provider and AI-endpoint connection tests) |
| Handover validation | Installation log | P-24 (files), P-28 (HTTPS from a node; the Bedrock site role's call to each approved model), P-31 (the secrets the installer asks for) |
| Installation | Installation log | P-09 (the processing group's live scale-up) |
| Readiness checks — platform | Readiness report (platform stage) | P-03 (operators), P-11 (search group boundary), P-16 (re-proof), P-17 (facts), P-18, P-19, P-22, P-34 (facts), the in-cluster hostname outcome (Section 6) |
| Platform verification | Platform verification report | P-17 (round-trip), P-20 (re-probe), delivery conformance (internal) |
| Administrative-plane verification | Admin verification report — **records whether it ran through your real network path or a tunnel** | P-23, P-24 (served chain), P-25, P-38 (both hostnames at the load balancer addresses) |
| Readiness checks — tenants | Readiness report (tenant stage) | Search health (consequence of P-11, P-17); P-35, P-37 (each Content Services tenant's own verification: its entries, the access map, extraction); P-36 (`tenant verify-login --cs`) |
| Readiness checks — maintenance | Readiness report (maintenance stage) | P-03 (maintenance role), P-18 (maintenance scope) |
| First sign-in | — (your administrators) | P-01, P-02, P-22, P-23, P-24, P-25 — end to end |
| First use | — (operations) | P-27, P-28, P-34 (first vended upload) |

---

*Maintained alongside the CTERA prerequisite registry — AWS, CTERA-managed infrastructure. Release CI verifies that this document, the registry, and the automated checks describe the same set.*
