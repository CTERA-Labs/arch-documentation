# Configuring Okta for CTERA platform administration

This guide covers the identity configuration required before installing the
CTERA platform with Okta as the identity provider: creating the sign-on
application, the two platform groups, and the claim that carries each
administrator's platform role.

The work is done once, in the Okta Admin Console, and takes about twenty
minutes. It produces three values the CTERA installer needs, plus, when the
cluster reaches Okta through the build-created route, Okta's address ranges
for your organization.

**Access to the installation host and the cluster is not part of this
guide.** On a site in AWS it is granted through three IAM roles in your AWS
account (`aws-iam-config-guide.md`). Sign-on through Okta also needs a
network route from the cluster to Okta, a choice made when the
infrastructure is built (the identity-provider route in your prerequisites
document). A site built with no route signs administrators in with the
platform's own password database, and this configuration waits until a
route exists. On a dual-network site (prerequisite P-38) the platform's
calls to Okta arrive from the site's three NAT addresses: where your Okta
organization restricts callers by network zone, admit those three.

---

## What the platform expects from any identity provider

The platform's sign-on service is the same for every identity provider. It
speaks standard OpenID Connect and expects:

| Item | Value |
|------|-------|
| Discovery | `<issuer>/.well-known/openid-configuration` answers, and names the same issuer |
| Client | A confidential web client (client ID and client secret), with the authorization-code and refresh-token grants |
| Redirect URI | `https://<admin-host>/dex/callback`, registered exactly |
| Scopes requested | `openid profile email offline_access`, nothing else |
| `preferred_username` claim | The user's email address |
| `roles` claim | The user's platform role values, `platform-admin` or `platform-viewer` (or the names you choose, recorded with your installer), present in the ID token without any other scope |
| `prompt=login` | Accepted: `cteraops login` asks for the user's credentials at every interactive sign-in |

This guide configures Okta to meet that list. Microsoft Entra meets it with
app roles (`entra-config-guide.md`).

---

## What this configures — and what CTERA can see

The platform delegates all administrator sign-in to your Okta organization.
Your administrators sign in with their normal Okta accounts; the platform
holds no passwords for them and applies no password or MFA policy of its
own — Okta's sign-on policies apply as for any other application.

Authorization uses **two Okta groups**, `platform-admin` and
`platform-viewer` (the names are yours to choose — tell your installer if
you change them). A claim named `roles` on a custom authorization server
puts the platform group a person belongs to, and only that group, in the
sign-in token.

**The application receives no access to your directory.** It holds no API
token, cannot list users or groups, and learns about a person only their
name, their Okta username, and which of the two platform groups they are in
— the claim's filter keeps every other group out of the token.

If a security review asks what this integration is permitted to do, the
answer is: *sign users in, and receive the platform group they belong to.*

---

## Before you begin

**Who must perform this.** An Okta **Super Administrator**, or an
administrator holding both the application and the API Access Management
administrator roles. Creating the claim and the access policy on an
authorization server needs the latter.

**Licensing.** The `roles` claim lives on a **custom authorization server**,
which requires Okta **API Access Management**. Okta's default organization
authorization server cannot carry it: there, group claims reach the token
only when the sign-in asks for a `groups` scope, which the platform never
asks for.

**Usernames.** The platform reads each person's email from
`preferred_username`, which Okta fills with the Okta username. Okta
usernames are email addresses by default; if your organization changed that,
tell your installer before you start.

**Network.** The platform's sign-on service calls your Okta organization
from the cluster, and your Okta organization or your firewall may restrict
who may call it. Decide before the install which address that call comes
from (see "Where the call comes from" below), and have the Okta network zone
and the egress firewall allow it. A site built with the AWS reference
network and `route/nat` reaches Okta through a NAT gateway; with
`route/customer` the call leaves through your own network's egress.

**Information to have ready.**

| Item | Description |
|------|-------------|
| Platform admin hostname | The FQDN your administrators will use to reach the platform, agreed with your CTERA installer. Appears below as `<admin-host>`. |
| Platform administrators | The people who administer the platform: they join `platform-admin` in Step 2. |

---

## Step 1 — Create the application

1. **Applications → Applications → Create App Integration.**
2. Sign-in method: **OIDC - OpenID Connect**. Application type: **Web
   Application**. Next.
3. **App integration name:** `CTERA platform` (any name).
4. **Grant type:** keep **Authorization Code** and select **Refresh
   Token**. Leave every other grant cleared.
5. **Sign-in redirect URIs:** remove the example and enter
   `https://<admin-host>/dex/callback` — exactly, with your admin hostname.
   **Sign-out redirect URIs:** remove the example; none is needed.
6. **Assignments:** choose **Limit access to selected groups** and leave the
   list empty for now (Step 3 assigns the groups). Save.
7. On the **General** tab, under **Client Credentials**, note the **Client
   ID**. Client authentication is **Client secret**; copy the secret from
   **Client Secrets**. Store it in your secrets vault; it is sent to the
   installer separately (see "What to send").

---

## Step 2 — Create the two platform groups

1. **Directory → Groups → Add group.** Name `platform-admin`. Save.
2. Repeat for `platform-viewer`.
3. Add your platform administrators to `platform-admin`, and anyone who
   should see the platform's admin screens read-only to `platform-viewer`.
   Group rules and directory-sourced groups work too: the claim reads the
   person's group memberships at sign-in.

---

## Step 3 — Assign the application

1. **Applications → Applications → CTERA platform → Assignments → Assign →
   Assign to Groups.**
2. Assign `platform-admin` and `platform-viewer`. Done.

Only people in an assigned group can sign in. Everyone else gets Okta's
"not assigned to this application" page.

---

## Step 4 — Choose the authorization server

**Security → API → Authorization Servers.**

- Use an existing custom authorization server, such as `default`, or
- **Add Authorization Server:** name `CTERA platform`, audience
  `ctera-platform` (the platform reads only ID tokens; the audience is
  required by the form and used by nothing). Save.

On the server's **Settings** tab, note the **Issuer** — for example
`https://<organization>.okta.com/oauth2/aus1a2b3c4d5e6f7g8h9`. This is the
issuer URL the installer needs. If your organization uses a custom domain,
the Issuer setting decides which address appears there; use the address the
Settings tab shows, exactly.

---

## Step 5 — Add the `roles` claim

On the authorization server: **Claims → Add Claim.**

| Field | Value |
|-------|-------|
| Name | `roles` |
| Include in token type | **ID Token**, **Always** |
| Value type | **Groups** |
| Filter | **Matches regex**, with the expression below |
| Include in | **Any scope** |

The filter expression:

```
^platform-(admin|viewer)$
```

Create. If you named the groups differently in Step 2, the expression
matches your names. The filter is what keeps your other groups out of the token —
never set it to match everything.

---

## Step 6 — Allow the application on the server

On the authorization server: **Access Policies → Add Policy.**

1. Name `CTERA platform`. **Assign to:** the following clients → `CTERA
   platform`. Create Policy.
2. **Add rule** to it:
   - **Grant type is:** Authorization Code. Refresh tokens follow from the
     application's Refresh Token grant (Step 1) and the `offline_access`
     scope.
   - **User is:** Any user assigned the app.
   - **Scopes requested:** Any scopes (or exactly `openid`, `profile`,
     `email`, `offline_access`).
   - Token lifetimes: Okta's defaults suit the platform. A refresh token
     that is not used for its idle lifetime simply makes the person sign in
     again.
3. Create Rule.

Without a matching policy, every sign-in stops at Okta with "Policy
evaluation failed for this request".

---

## Step 7 — Verify before handing over

This confirms the configuration while it is still easy to change. It needs
no CTERA software.

On the authorization server: **Token Preview.**

| Field | Value |
|-------|-------|
| OAuth/OIDC client | `CTERA platform` |
| Grant type | Authorization Code |
| User | someone in `platform-admin` |
| Scopes | `openid`, `profile`, `email`, `offline_access` |

**Preview Token**, then open the **id_token** tab. Confirm:

| Check | Expected |
|-------|----------|
| `roles` | `["platform-admin"]` — the claim and the group work |
| `preferred_username` | the person's email address |
| `iss` | the Issuer from Step 4, exactly |
| `aud` | the Client ID from Step 1 |
| other group names | **absent** — the filter keeps them out |

If `roles` is missing, check the claim (Step 5: ID Token, Always, the
filter) and the person's group membership (Step 2). If the preview names a
policy error, check Step 6.

---

## What to send to your CTERA installer

| Value | Where to find it | Sensitive |
|-------|------------------|-----------|
| Issuer URL | Step 4 — the authorization server's **Settings** tab | No |
| Client ID | Step 1 — the application's **General** tab | No |
| Group names | `platform-admin` and `platform-viewer`, or the names you chose | No |
| Okta address ranges | Only when the cluster reaches Okta through the build-created route: the IPv4 ranges of your organization's Okta cell (below) | No |
| Client secret | Step 1 — **Client Secrets** | **Yes** |

**Okta's address ranges.** Okta serves each organization from one cell and
publishes the address ranges of every cell in
`https://s3.amazonaws.com/okta-ip-ranges/ip_ranges.json`. Your
organization's cell is shown at the bottom of the Admin Dashboard, next to
the Okta version. Send the IPv4 ranges listed for that cell. The platform's
sign-on service talks only to your organization's Okta address, so those
ranges are all the route needs; your users' browsers reach Okta through your
own network as for any other application. When Okta changes a cell's
ranges, the route is updated with the next infrastructure apply.

The non-sensitive values are recorded in the platform's durable
configuration. The client secret is passed separately, stored in your
secrets manager, and is not retained on the installation host.

---

## Where the call comes from

The sign-on service reaches `https://<organization>.okta.com` (or your
custom domain) on port 443 from the cluster. What Okta and your firewall
see depends on the route chosen at build time (the identity-provider route
of `cteraops init`):

| Route | Source address Okta sees | What to allow |
|---|---|---|
| `route/nat`, VPC with its own internet path | The NAT gateway's public address (an Elastic IP; `terraform output` lists it) | That address, in Okta's network zone if you use one, and nothing else on your side |
| `route/customer` | Whatever your network does with the cluster's traffic | Your own egress rules |
| `proxy` | The proxy | The proxy's address |

Okta Gov and Okta for Defense organizations (`okta-gov.com`,
`okta.mil`) publish their own ranges; use the file for your cell. The
installer's account check fails an issuer that is the Okta organization's
address instead of the authorization server's (Step 4), before anything is
built.

Okta's own ranges (the destination side) are in the file named in "What to
send": those are the addresses the platform's NAT door is narrowed to. The
two lists are different: **Okta's ranges** are where the platform may go,
and **the platform's address** is what Okta must allow to come from.

## What the platform checks during installation

Before it finishes, the platform verifies this configuration from inside the
cluster: it reads the authorization server's OpenID configuration, presents
the client ID and secret to Okta, and confirms the redirect URI you
registered is the one it will use. If one of them is wrong, the
installation stops with a message naming which one.

- The secret check uses a client-credentials request. Okta answers it with
  `invalid_client` when the secret is wrong, which fails the check, and with
  `unauthorized_client` when the application does not allow that grant —
  the case for this guide's application, which reports the secret check as
  skipped, not failed. A wrong secret is then caught at the first sign-in.
- These checks appear in Okta's System Log as failed requests from the
  application. That is expected during installation.
- No check signs a user in. Whether a person's role arrives is proven by
  Step 7 and by the first real sign-in after installation.

---

## Ongoing obligations

- **Client secret rotation.** Okta client secrets do not expire unless your
  organization's policy says so. To rotate one, generate a new secret on the
  application, give it to CTERA, and deactivate the old one only after the
  platform runs with the new value.
- **Access reviews.** Platform access follows membership in the two groups,
  read at every sign-in. There is no separate list inside the platform.
- **Hostname changes.** If the platform's admin hostname changes, the
  redirect URI in Step 1 changes with it.
- **Address ranges.** With the build-created route, keep the ranges in step
  with Okta's published file for your cell.

---

## Troubleshooting

| Symptom | Cause | Resolution |
|---------|-------|------------|
| "User is not assigned to the client application" | The person is in neither assigned group | Add them to `platform-admin` or `platform-viewer` (Step 2), and check Step 3 |
| Sign-in succeeds but the platform shows no permissions | `roles` did not reach the ID token | Check with Step 7: the claim must be ID Token, Always, Any scope, and its filter must match the group names |
| "Policy evaluation failed for this request" | No access policy rule on the authorization server covers the application or the grant | Step 6 |
| The platform's check reports the client secret rejected (`invalid_client`) | The secret was mistyped, or was rotated in Okta | Copy the current secret from the application and supply it again |
| The platform's check cannot read the OpenID configuration | The issuer is the organization's (`https://<organization>.okta.com`) instead of the authorization server's, or the cluster has no route to Okta | Use the Issuer from Step 4; check the identity-provider route |
| Sign-in asks for the password every time `cteraops login` runs | Expected: the platform asks the identity provider for a fresh sign-in at every interactive `cteraops login` | Nothing to change |
