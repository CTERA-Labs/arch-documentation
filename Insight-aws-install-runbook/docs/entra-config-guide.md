# Configuring Microsoft Entra ID for CTERA platform administration

This guide covers the identity configuration required before installing the
CTERA platform: registering an application in your Microsoft Entra ID tenant
and deciding which of your people administer the platform.

The work is done once, in the Microsoft Entra admin center, and takes about
fifteen minutes. It produces four values that the CTERA installer needs —
plus, on a site in Azure, the object IDs of the platform access groups
described just before Step 1.

**A site in AWS uses this guide for sign-on only.** There, access to the
installation host and the cluster is granted through three IAM roles in
your AWS account, not through Entra groups — your IAM administrator
follows `aws-iam-config-guide.md` for that part. Sign-on through Entra
also needs a network route from the cluster to Entra, a choice made when
the infrastructure is built (the identity-provider route in your
prerequisites document). A site built with no route signs administrators
in with the platform's own password database, and this registration
waits until a route exists.

---

## What this configures — and what CTERA can see

The CTERA platform delegates all administrator sign-in to your Entra tenant.
Your administrators sign in with their normal corporate accounts; the platform
holds no passwords for them and applies no password policy of its own.

Authorization uses **app roles**. You define two roles on the application —
their Value names are yours to choose to fit your naming standard;
`platform-admin` and `platform-viewer` are the defaults this guide shows —
and assign your own groups to them.
When someone signs in, Entra includes only the role they hold in the sign-in
token.

**The application requests no permission to read your directory.** It cannot
enumerate users, list groups, resolve group memberships, or query anyone it
has not been shown. The only information it receives about a person is their
name, their username, and the role you assigned them. The single consent your
administrator grants covers sign-in and nothing else.

If a security review asks what this integration is permitted to do, the answer
is: *sign users in, and receive the role you assigned them.*

---

## Before you begin

**Who must perform this.** An account holding **Cloud Application
Administrator**, **Application Administrator**, or **Global Administrator** in
the tenant. A standard user account cannot complete these steps — in most
tenants it cannot even create the application registration. Identify this
person early; needing to find them mid-install is the most common cause of
delay.

**Licensing.** Assigning a **group** to a role requires Microsoft Entra ID P1
or P2. On Entra ID Free you can assign individual **users** only. Check under
*Entra ID → Overview*, which names the plan.

**Information to have ready.**

| Item | Description |
|------|-------------|
| Platform admin hostname | The FQDN your administrators will use to reach the platform, agreed with your CTERA installer. Appears below as `<admin-host>`. |
| Administrator group | The security group whose members should administer the platform. See the constraints in Step 5. |

**A note on the portal.** Microsoft is rolling out a redesigned Authentication
page, so your screens may differ from any given screenshot. Where the layout
has changed, this guide names both. Menu labels also differ between the
Microsoft Entra admin center (`entra.microsoft.com`) and the Azure portal;
either can be used.

---

## Before the steps — create the platform access groups

*Sites in Azure only. On a site in AWS skip to Step 1: the three access
tiers below are IAM roles there (`aws-iam-config-guide.md`), and no Entra
group is needed for them.*

Separate from the sign-on application this guide configures, the platform
needs **up to three plain security groups** in your directory. These govern
who may touch the installation host and the cluster — a different concern
from the app roles in Step 3, which govern who may use the platform's admin
screens. Plain security groups need no Entra license.

| Group | Who belongs in it | What membership grants |
|---|---|---|
| Installation admins | The people who install and upgrade the platform | Cluster administration, exercised through each person's own sign-in — **required; without at least one member, nobody can install or administer the cluster** (no other admin credential exists, by design) |
| Maintenance | The people who run maintenance procedures (credential rotation, emergency access) | Write access scoped to the platform's own areas of the cluster — optional; a small site may let the installation admins cover this |
| Everyday operators | Everyone who delivers releases, checks status, or collects diagnostics | Shell access to the installation host AND read-only cluster observation, both exercised through each person's own sign-in — one membership covers the whole day-to-day tier |

Create them under *Entra ID → Groups → New group* (type: Security), note each
group's **Object ID**, and hand the IDs to your CTERA installer together with
the four values from the steps below. The installer folds the IDs into a
generated infrastructure inputs file, which your infrastructure team reviews
and applies — that binds the groups to the right roles, and from then on
access is granted and revoked purely by group membership. Make sure the
person running the install is in the installation-admins group **before
install day**; membership changes take a few minutes to take effect.

Whether membership in the two admin groups is permanent or activated
just-in-time (Privileged Identity Management, requires Entra ID P2) is your
policy — the platform works with either.

The full permission details, including the cloud roles behind each group and
how revocation behaves, are in `bastion-access-permissions.md`.

### Conditional Access: nothing to change

Cluster administration deliberately adds **no new sign-in flow and no
Conditional Access surface**. The administrator's cluster credential is
minted on their own corporate laptop from the cloud sign-in they already
hold (the same `az login` session used for everything else in the
install; on a site in AWS, their AWS sign-in) — so your existing policies
apply exactly as they do today:
compliant device, trusted location, MFA, all evaluated on the laptop at
the moment of that ordinary sign-in. There is no sign-in from the
installation host, no device-code flow, and nothing to exclude anyone
from.

If a security review asks how the platform interacts with device-code
restrictions, trusted-location policies, or compliant-device
requirements, the answer is the same for all three: it doesn't — no
sign-in originates anywhere but the administrator's own laptop.

---

## Step 1 — Register the application

1. Sign in to [entra.microsoft.com](https://entra.microsoft.com).
2. Confirm you are in the correct tenant — the account menu at the top right
   names the current directory. Use **Switch directory** if not.
3. Go to **Entra ID → App registrations → + New registration**. If the left
   navigation is collapsed, type `App registrations` into the search box at
   the top of the page.
4. Complete three fields:

   | Field | Value |
   |-------|-------|
   | Name | `ctera-admin-dex` |
   | Supported account types | **Single tenant only — \<your tenant\>** (Microsoft's documentation calls this "Accounts in this organizational directory only") |
   | Redirect URI | Platform **Web**, value `https://<admin-host>/dex/callback` |

5. Select **Register**.

The redirect URI must match the platform's hostname exactly, including the
`/dex/callback` path. It can be corrected later if the hostname changes.

From the **Overview** page that opens, record the **Application (client) ID**
and the **Directory (tenant) ID**.

---

## Step 2 — Create a client secret

1. In the application, select **Certificates & secrets → Client secrets →
   + New client secret**.
2. Give it a description (for example, `ctera-platform`) and an expiry.
   Microsoft's maximum is 24 months.
3. Select **Add**, then **immediately copy the value in the `Value` column** —
   not `Secret ID`. It is displayed only once. If it is lost, delete the secret
   and create another.

Transfer the secret to your CTERA installer over a channel appropriate for a
credential. It is stored in your own secrets manager and never written to disk
on the installation host.

> **Diary this date.** When the secret expires, administrator sign-in stops
> working, with no prior warning from the platform. See *Ongoing obligations*.

---

## Step 3 — Define the two platform roles

1. In the application, select **App roles → + Create app role**.
2. Create the administrator role:

   | Field | Value |
   |-------|-------|
   | Display name | `CTERA Platform Admin` |
   | Allowed member types | **Users/Groups** |
   | Value | `platform-admin` |
   | Description | Full administrative access to the CTERA platform |

3. Select **Apply**, then **+ Create app role** again for the viewer role:

   | Field | Value |
   |-------|-------|
   | Display name | `CTERA Platform Viewer` |
   | Allowed member types | **Users/Groups** |
   | Value | `platform-viewer` |
   | Description | Read-only access to the CTERA platform |

4. Select **Apply**.

The **Value** field is what the platform matches on. The values shown are
the defaults — you may choose your own to suit your naming standard; the
answers file's `roleMappings` records which of your values holds which
platform role (with the defaults, that mapping is one-to-one). Display
names and descriptions are what your administrators see when assigning
people, and may be worded to suit your organisation.

No changes are needed under **Token configuration**. The role is included in
the sign-in token automatically once someone is assigned.

---

## Step 4 — Require assignment

1. Go to **Entra ID → Enterprise applications → All applications** and open
   **ctera-admin-dex**. This is the same application seen from a different
   view; role assignment is managed here rather than under *App registrations*.
2. Select **Properties**, set **Assignment required?** to **Yes**, and
   **Save**.

With this enabled, only people you explicitly assign can authenticate to the
platform at all. Everyone else is refused by Entra before reaching it. Because
the assignment list and the role list are the same list, this costs no extra
administration.

---

## Step 5 — Assign your administrators

1. In the same enterprise application, select **Users and groups → + Add
   user/group**.
2. Under **Users and groups**, select your administrator group (or, on Entra
   ID Free, individual users).
3. Under **Select a role**, select **CTERA Platform Admin**.
4. Select **Assign**.
5. Repeat for **CTERA Platform Viewer** with the group that should have
   read-only access.

Three constraints apply, and each produces a confusing failure if missed:

- **Security groups only.** Entra allows only security groups and
  security-enabled Microsoft 365 groups to be assigned to an application. A
  mail distribution list cannot be assigned and will not appear in the
  selector. If your platform administrators are currently identified by a
  distribution list, create a security group for this purpose.
- **Nested groups do not work.** Assignment does not cascade: if you assign a
  parent group, members of its child groups receive nothing. Only direct
  members of the assigned group get the role. Assign the group that directly
  contains the people.
- **Group assignment requires P1 or P2.** On Entra ID Free, assign individual
  users instead. The resulting sign-in token is identical either way.

The failure mode for all three is the same and is easy to misread: the person
signs in successfully but has no permissions in the platform. Step 7 detects
this before it reaches your users.

---

## Step 6 — Grant consent

1. Return to **App registrations → ctera-admin-dex → API permissions**.
2. Review what is listed. It should contain only Microsoft Graph delegated
   permissions covering sign-in and basic profile — no directory, group, or
   user-listing permissions.
3. Select **Grant admin consent for \<tenant\>** and confirm.

Granting consent once, centrally, means individual administrators are never
shown a consent dialog when they first sign in. The two permissions read, in
Microsoft's wording:

- *View your basic profile* — the name and username of the person signing in.
- *Maintain access to data you have given it access to* — the ability to keep
  a session alive without re-prompting. Microsoft's own description notes that
  it grants no additional access.

This permission is **requested by default** and needs consent like the
others. If your organization's policy will not grant it, tell your CTERA
contact — the platform is then configured not to request it
(`sso.connector.offlineAccess: false` in the answers file): every sign-in
still works, and sessions simply end after one hour instead of renewing
quietly for a working day. What does NOT work is granting nothing and
saying nothing — a requested-but-unconsented permission fails every
sign-in with an "admin approval required" error (AADSTS65001).

**What users see at sign-in.** At each interactive `cteraops login`, Entra
shows its *Pick an account* page, even with one account signed in. That is
expected: it is what the platform asks for instead of a consent screen. It
appears only at an interactive sign-in: the platform's refresh tokens (valid
if unused for 8 hours, 24 hours at most) renew the one-hour sign-in silently,
so in practice it is once per working day. Browser logins (ArgoCD, Argo
Workflows, Grafana, OpenSearch Dashboards) do not ask for offline access and
send no `prompt` at all.

---

## Step 7 — Verify before handing over

This confirms the configuration is correct while it is still easy to change.
It requires no CTERA software and can be done immediately.

1. Go to **Authentication** (labelled **Authentication (Preview)** in the new
   experience). Add a second redirect URI, `https://jwt.ms`, to the **Web**
   platform.
2. Enable **ID tokens (used for implicit and hybrid flows)**. In the new
   experience this is on the **Settings** tab of the Authentication page; in
   the previous one it is a checkbox further down the same page.
3. Save, wait about a minute for the change to take effect, then open the
   following URL in a browser, substituting your tenant ID and client ID:

   ```
   https://login.microsoftonline.com/<tenant-id>/oauth2/v2.0/authorize?client_id=<client-id>&response_type=id_token&redirect_uri=https%3A%2F%2Fjwt.ms&scope=openid+profile+email&response_mode=fragment&nonce=verify
   ```

4. Sign in as somebody who should be a platform administrator. The `jwt.ms`
   page decodes the resulting token.

Confirm all of the following:

| Check | Expected |
|-------|----------|
| `roles` | `["platform-admin"]` — the assignment is working |
| `groups` | **absent** — confirms no directory information is disclosed |
| `aud` | your Application (client) ID |
| `iss` | `https://login.microsoftonline.com/<tenant-id>/v2.0` |

5. **Remove the `https://jwt.ms` redirect URI and disable ID tokens again.**
   They exist only for this check and are not part of the platform
   configuration.

If `roles` is missing or empty, the person is not assigned, or is only an
indirect member of an assigned group. Re-check Step 5.

---

## What to send to your CTERA installer

| Value | Where to find it | Sensitive |
|-------|------------------|-----------|
| Directory (tenant) ID | Application → Overview | No |
| Application (client) ID | Application → Overview | No |
| Issuer URL | `https://login.microsoftonline.com/<tenant-id>/v2.0` (Azure Government: `https://login.microsoftonline.us/<tenant-id>/v2.0` — see Appendix B) | No |
| Client secret | Step 2 — the `Value` column | **Yes** |

The three non-sensitive values are recorded in the platform's durable
configuration. The client secret is passed separately, stored in your secrets
manager, and is not retained on the installation host.

---

## What the platform checks during installation

Once installed, the platform verifies this configuration from inside the
cluster before it finishes: it reads your tenant's OpenID configuration,
confirms the application accepts the client ID and secret, and confirms the
redirect URI you registered is the one it will use. If any of those is wrong,
the installation stops with a message naming which one — rather than
completing and failing at somebody's first sign-in.

Two things worth knowing:

- These checks appear in your tenant's sign-in and audit logs as failed
  requests from the platform's application. That is expected during
  installation and is not a sign of a problem.
- No check ever signs a user in. Whether a person's **role** arrives
  correctly is proven by Step 7 above, and by the first real sign-in after
  installation.

---

## Ongoing obligations

- **Client secret rotation.** The secret expires on the date set in Step 2, up
  to 24 months out. When it expires, administrator sign-in fails. Create a new
  secret before that date and provide it to CTERA; the platform accepts the
  new value without downtime.
- **Access reviews.** Platform access follows your group membership live.
  Adding or removing someone from the assigned group changes their platform
  access at their next sign-in — there is no separate list inside the platform
  to maintain.
- **Hostname changes.** If the platform's admin hostname ever changes, the
  redirect URI in Step 1 must be updated to match.

---

## Troubleshooting

| Symptom | Cause | Resolution |
|---------|-------|------------|
| `AADSTS50105` — user not assigned to a role for the application | Assignment is required (Step 4) and this person is not assigned | Assign the person, or a security group directly containing them, in Step 5 |
| Sign-in succeeds but the platform shows no permissions | No role reached the token — usually an unassigned user, or membership only via a nested group | Verify with Step 7; assign the directly-containing group |
| `AADSTS700054` — `response_type 'id_token' is not enabled` | Step 7's ID-token setting was not saved, or the redirect URI was added under a platform type other than Web | Re-check both on the Authentication page, save, wait a minute, retry |
| `AADSTS7000215` — invalid client secret | Secret expired, or `Secret ID` was copied instead of `Value` | Create a new secret and copy the `Value` column |
| Your group does not appear in the assignment selector | It is a distribution list, or the tenant is on Entra ID Free | Create a security group; or assign individual users |
| Administrators are prompted to consent at first sign-in | Admin consent was not granted | Complete Step 6 |
| Non-administrators get "Approval required" (`AADSTS90095`, then `AADSTS65004` after "Back to app") at every `cteraops login`, although Step 6 shows every permission granted | The platform requested a consent screen at sign-in (`prompt=consent`) | Upgrade the platform; nothing changes in Entra. Check in the browser's network log that the `authorize` request carries `prompt=login`, not `prompt=consent` |

---

## Appendix A — If app-role assignment does not fit your directory

The configuration above cannot express two situations: administrators
identified by a mail distribution list, and administrators who are members of
an assigned group only indirectly, through nesting.

An alternative configuration exists for these cases. Instead of receiving a
role, the platform queries Microsoft Graph at each sign-in to resolve the
signed-in user's group memberships, which resolves nesting and works with
distribution lists.

The trade-off is explicit and should be reviewed by whoever approves
permissions in your tenant. That configuration requires granting the
application the **`Directory.Read.All`** delegated permission with tenant
administrator consent. That permission allows the application to read
directory data — users, groups, and memberships — while a user is signed in.
It is broader than anything the primary configuration requires, and it makes
platform sign-in dependent on outbound network access from the platform's
cluster to `login.microsoftonline.com` and `graph.microsoft.com`.

Most organisations should prefer the primary configuration and create a
security group where one is missing. Discuss this appendix with your CTERA
contact before adopting it.

---

## Appendix B — Azure Government tenants

If your tenant lives in Azure Government, every step in this guide applies
unchanged — the same application registration, the same two app roles, the
same assignment and consent steps. Only the addresses differ:

- **Command line.** Before signing in with the Azure CLI (for example, to
  look up the group object IDs), point it at the Government cloud once:

  ```bash
  az cloud set --name AzureUSGovernment
  az login
  ```

- **Portal.** The Microsoft Entra admin center is at
  [entra.microsoft.us](https://entra.microsoft.us) rather than
  `entra.microsoft.com`. The pages, menus, and field names are the same.

- **Issuer URL.** The value you send to your CTERA installer takes the
  Government form:

  ```
  https://login.microsoftonline.us/<tenant-id>/v2.0
  ```

- **Step 7 verification.** Use `login.microsoftonline.us` in the
  verification URL:

  ```
  https://login.microsoftonline.us/<tenant-id>/oauth2/v2.0/authorize?client_id=<client-id>&response_type=id_token&redirect_uri=https%3A%2F%2Fjwt.ms&scope=openid+profile+email&response_mode=fragment&nonce=verify
  ```

  In the decoded token, expect `iss` to read
  `https://login.microsoftonline.us/<tenant-id>/v2.0`.

Everything else in this guide — roles, groups, licensing, consent, the
troubleshooting table — is identical by design.

---

## Notes for CTERA engineering

*Internal — not for customer distribution.*

Established empirically against the Ctera Sandbox tenant
(`607320f8-c99d-472a-bc37-8779de3a5632`) on 2026-08-16, using a live token
capture:

- **Design choice.** App roles supersede the group-claims and Graph-lookup
  approaches recorded in `ADMIN_SSO_SPEC.md` §5/§6/P5. Microsoft's own guidance
  recommends app roles over group claims for authorization. The spec's P5
  ("`User.Read` + `GroupMember.Read.All`") is incorrect for the dex `microsoft`
  connector, which hardcodes `directory.read.all` whenever a client requests
  groups — the custom `scopes` field cannot displace it. That connector is now
  the Appendix A fallback, not the primary path.
- **Connector shape (implemented).** The dex generic `oidc` connector against
  `https://login.microsoftonline.com/<tenant>/v2.0`, id `ctera-idp`, with
  `insecureEnableGroups: true`, `promptType: login` (dex otherwise
  sends `prompt=consent` with offline access, which forces Entra's consent
  screen on users who may not consent) and a `claimMapping` rendered from
  an explicit intake `claims` block. There is no Entra-specific connector
  type — Entra is an ordinary OIDC provider once authorization arrives as a
  claim.
- **One sign-on configuration for every identity provider.** The connector
  is dex's generic `oidc` type and dex cannot leave `prompt` out of an
  offline-access request, so the value is one every supported provider
  documents with the same meaning: `login` (OpenID Connect Core), which
  Entra and Okta both document as "ask for the credentials" and neither
  treats as consent. It applies only at an interactive `cteraops login`;
  refreshes stay silent and browser sign-ins send no `prompt`. A provider
  is supported when it meets the contract in `okta-config-guide.md` ("What
  the platform expects from any identity provider"): Entra with app roles,
  Okta with a custom authorization server's `roles` claim. Google documents
  only `none`, `consent` and `select_account`, so it is not a supported
  provider.
- **Two claims are absent from Entra ID tokens**, both confirmed by live token
  capture, both expressed as intake rather than hidden defaults:
  `claims.email: preferred_username` (no `email` claim for accounts without a
  mailbox) and `claims.emailVerified: none` (Entra never emits
  `email_verified`, and dex rejects unverified emails without the override).
- **`roleMappings` keeps its shape.** Under app roles the `groups:` values are
  the app role Values the customer chose, so the mapping looks like an
  identity function — but it is the seam that lets a customer name the app
  roles to suit their own standard with no code change.
- **Probe classifications are measured, not assumed** (live tenant, Aug 2026).
  Two plausible designs were disproved: an authorize request without
  `prompt=none` returns HTTP 200 for a correct config, a wrong client ID and
  an unregistered redirect URI alike; and an authorization_code exchange with
  a bogus code answers `invalid_grant` whatever the secret is. What works:
  `client_credentials` separates `unauthorized_client`/`AADSTS700016` (wrong
  client ID) from `invalid_client`/`AADSTS7000215` (wrong secret), and
  `prompt=none` makes "did it redirect back to us" the redirect-URI verdict.
- **Untested in sandbox:** group-to-role assignment, because the tenant is on
  Entra ID Free (P1 required) and a trial was declined. The resulting token is
  identical for user and group assignment, so the platform-side path is fully
  covered; what remains unverified is the customer's assignment gesture and
  the selector behaviour for distribution lists. Worth confirming on any P1
  tenant before first customer use.
- **Portal drift:** the new *Authentication (Preview)* experience moves
  implicit-grant settings to a **Settings** tab and replaces the inline
  *Add URI* control with **+ Add Redirect URI**. Account-type wording is
  "Single tenant only — \<tenant\>", not the phrasing in Microsoft's
  documentation. Both were encountered live; screenshots will date quickly.
