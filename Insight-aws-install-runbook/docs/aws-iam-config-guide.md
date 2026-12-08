# Configuring AWS IAM for CTERA platform administration

**Audience:** the IAM administrator of the AWS account that hosts the
CTERA platform.

**Time:** about twenty minutes, once. Everything here is standard IAM —
roles, trust policies, two permissions boundaries — reviewable by your
security team before anything is granted, and auditable in CloudTrail
afterward.

## What this configures — and what CTERA can see

The platform's cluster access is built on **your IAM roles**: people
administer the cluster as themselves, through roles you create and
control. CTERA's tooling never holds a standing credential — every
session is a short-lived token minted from the operator's own AWS
sign-in, and every grant is one you can read in this guide before
creating it.

Four identities, four jobs:

| Role | Holds | Used for |
|---|---|---|
| provisioner | fenced infrastructure-build rights, capped by a permissions boundary; every role it creates is capped by a second one, the workload boundary | applying the platform's terraform — and nothing else; it has NO cluster access |
| platform admins | an EKS access entry with cluster-admin | install, the step-down that applies day-to-day permissions, upgrades that change cluster machinery |
| platform operators | an EKS access entry carrying a Kubernetes group name | day-to-day observation and deliveries — read-almost-everything (Secrets excluded), applied inside Kubernetes, never a cloud policy |
| ceremony | an EKS access entry carrying a Kubernetes group name | scoped maintenance flows (credential rotation, break-glass) |

The separation is deliberate: **who may build the infrastructure** and
**who may administer what runs on it** are different roles with
disjoint rights, so your audit can always answer "who could have done
this" cleanly.

## Before you begin

**The partition.** Every ARN in this guide is written `arn:<partition>:`.
Replace `<partition>` with `aws` in a standard AWS account and with
`aws-us-gov` in an AWS GovCloud (US) account, in every policy file, in
every trust policy and in the role ARNs you hand over. A role ARN with the
other partition is refused by the readiness checks, and a policy that
names the wrong partition grants nothing, so the first call fails with
`AccessDenied`. In GovCloud the sign-in is a GovCloud profile: a
commercial profile in the same terminal is the commonest cause of
`AccessDenied` there (`cteraops doctor` shows the sign-in's partition).

You need:

- Admin access to the target account (creating roles and policies).
- The list of people (or your SSO permission sets) who will hold each
  tier. Fewer distinct tiers is acceptable for a small site — the
  installer's tooling folds missing tiers onto the admins and says so
  out loud — but separate roles per tier are the recommended setup.
- A decision on the **naming prefix** (default `ctera`) — every
  platform resource name derives from it, including the role names
  below.

One trap worth knowing before writing any trust policy: an SSO user's
running identity is an assumed-role **session**
(`arn:<partition>:sts::…:assumed-role/AWSReservedSSO_…/user@example.com`).
Trust policies must name the **underlying role**
(`arn:<partition>:iam::…:role/aws-reserved/sso.amazonaws.com/AWSReservedSSO_…`)
— a session ARN in a trust policy pins access to that exact session
name and breaks when it expires. Find your permission-set role ARNs
with:

```bash
aws iam list-roles --path-prefix /aws-reserved/sso.amazonaws.com/ --query "Roles[].Arn"
```

## Step 1 — Create the provisioner (the delegated corner)

The platform's terraform never runs with your admin rights: it runs as
a **provisioner role you create**, whose rights are three reviewable
policies and whose ceiling is a permissions boundary. A second
boundary, the **workload boundary**, is the ceiling of every role the
provisioner creates. The policy
documents live in the platform's infrastructure repository
(`eks-reference-impl`, directory `bootstrap-provisioner/`) — they are
the exact bytes applied, so what your security team reviews is what
runs. Highlights your reviewers will care about:

- IAM writes are name-fenced: the provisioner can create and manage
  roles and policies only under `<prefix>-platform-*`, and can pass
  roles only to three services (EKS, EC2, and EKS Pod Identity for the
  one association the build creates).
- No role it creates can be an admin role: it may create a role only
  when the role carries the workload boundary, and attach only the
  site's own policies and six named AWS-managed ones. The workload
  boundary caps each site role at the site's compute, cluster,
  registry path, secrets, buckets and calls to any Amazon Bedrock
  model — no IAM writes.
- Its own boundary denies it IAM user/access-key creation, boundary
  tampering, any other boundary on a new role, and every change to its
  own policies, boundaries and trust — it cannot unfence itself.
- The cluster's OIDC provider is tag-fenced like EC2: created only
  carrying the platform's project tag, changed and deleted only when
  it carries it.
- S3 rights are exact-name: the terraform state bucket (its
  configuration and the state objects), and the bundle store and the
  two platform data buckets (configuration only — no object is read or
  written, with one exception: deleting the backup bucket's objects,
  so a tear-down can empty it).
- EC2 rights are tag-fenced: resources must be *born* carrying the
  platform's project tag, and only resources carrying it can ever be
  modified or deleted. The provisioner cannot touch EC2 resources that
  are not the platform's own.
- The project tag is the site's identity for these fences
  (`tags.project` in the site's tfvars, default `ctera-platform`).
  Give each site in an account its own value, and give the account's
  other OIDC providers (other clusters, CI) a project tag of their
  own: a provider with no project tag can be brought inside a site's
  fence.
- Trust policies are not fenced: IAM has no condition on their
  content, so the provisioner could let a principal outside the site
  assume a site role — capped at the workload boundary. Forbid that
  on your side if your account must (an SCP, or IAM Access Analyzer).
- The role's name is deterministic — `<prefix>-platform-provisioner` —
  and the infrastructure inputs file the installer's interview writes
  expects exactly that name, so nothing needs to be copied between
  teams.

Create it by applying the `bootstrap-provisioner` terraform root with
admin credentials (once), or have your IAM team create the same role
from the reviewed policy files through your own change process. Either
way, note who may assume it: by default the applying identity, or the
principals you list explicitly. That trust is the whole of what the
person or pipeline running the later applies needs: they sign in as
themselves and terraform assumes the provisioner for every resource
and for the terraform state alike, so they hold no permission of their
own on the state bucket. They never assume the provisioner in their
shell first — the role does not trust itself.

Re-apply the same root, with admin credentials, in four situations:
the region changes (the policies are region-pinned); the site's route
to its identity provider or to its AI endpoint becomes the
build-created door (`route/nat` — its gateway, NAT, address and
prefix-list grants render only under that route); the site's network
layout changes between one range and two (the dual-network grants
render only under that layout, Step 4); or a new release of
the platform terraform changes the policy files themselves. Each
changes the fence, not just the environment; the environment apply is
refused until the fence has the change. Offering Claude on Amazon
Bedrock (`bedrock = true`) is not one of them: the fence already covers
its site role, the role's policy and its endpoint.

## Step 2 — Create the three tier roles

Each tier is an ordinary IAM role. Its **trust policy** lists who may
wear it; its **permissions policy** is small — the real cluster
authority comes from the access entries in step 3, not from IAM.

Trust policy (same shape for all three; list every principal that
holds the tier):

```bash
cat > tier-trust.json <<'EOF'
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "AWS": ["<the underlying role or user ARNs holding this tier>"] },
    "Action": "sts:AssumeRole"
  }]
}
EOF

aws iam create-role --role-name <prefix>-tier-admins    --assume-role-policy-document file://tier-trust.json
aws iam create-role --role-name <prefix>-tier-operators --assume-role-policy-document file://tier-trust.json
aws iam create-role --role-name <prefix>-tier-ceremony  --assume-role-policy-document file://tier-trust.json
```

(Role names are your choice — these are the conventional ones — with
one constraint: they must not begin with the platform's naming prefix
followed by `-platform-` (for the default prefix, `ctera-platform-`).
That range is the set of IAM names the provisioner role from step 1 is
allowed to create and modify; a tier role inside it could have its
trust policy rewritten by the infrastructure build, which is exactly
the separation these roles exist to keep. Widening access later is
just adding a principal to a trust policy: an IAM-only change,
effective immediately, no rebuild.)

Permissions: each tier needs a small "around the cluster" surface —
finding the installation host and opening its access channel, and
reading the cluster's connection facts. Admins additionally hold the
root file-install channel:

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

cat > admin-access.json <<'EOF'
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Action": ["eks:DescribeCluster", "ec2:DescribeInstances",
                 "ssm:StartSession", "ssm:SendCommand",
                 "ssm:GetCommandInvocation",
                 "ec2-instance-connect:SendSSHPublicKey",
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

aws iam put-role-policy --role-name <prefix>-tier-admins    --policy-name platform-operator-access --policy-document file://admin-access.json
aws iam put-role-policy --role-name <prefix>-tier-operators --policy-name platform-operator-access --policy-document file://operator-access.json
aws iam put-role-policy --role-name <prefix>-tier-ceremony  --policy-name platform-operator-access --policy-document file://operator-access.json
```

**The two load-balancing reads are verification — on every tier role.**
`elasticloadbalancing:DescribeTargetGroups` and
`elasticloadbalancing:DescribeTargetHealth` let platform verification
read, under the tier's own sign-in, which platform gateway pods the
site's load balancer reaches and why any of them is unhealthy, where the
platform is exposed through a load balancer. They read, never change,
and every tier carries them because verification runs at every tier.
Without them that verification fails, naming the missing action.

**The two S3 statements are the bundle store — on every tier role.**
Release delivery mirrors the platform bundle and each tenant release
from the engineer's laptop into the site's bundle store — an S3 bucket the platform terraform
creates under the deterministic name
`<prefix>-platform-bundle-<account>` (the same prefix and account the
provisioner role name and the state bucket are built from); the
installation host reads it with its own identity. The admin role
writes it during installation (the host-provisioning step places
`kubectl` in the store), the operator role for every platform delivery
and every tenant release a tenant apply delivers or the site no longer
needs — reading a tenant release's lockfile back to see whether the site
already holds it, and copying the newest held release inside the store
to seed a new one, which is why the object statement carries
`s3:GetObject` beside the write and delete — and the ceremony role
carries the same statements because the tiers
are a ladder: a higher tier never holds less than a lower one, and a
tooling step that moves between tiers must never fail on a permission
the lower tier already had. Because the name is known before anything
is applied, the roles name it from the day they are created — the
bucket may not exist yet when you write the policy, and that is fine.
Nothing is attached or changed after the terraform apply. Fill in
`<prefix>` from the site's tfvars and `<account>` with the 12-digit
account id.

**The generated policy.** `cteraops check-account` tests each tier role
against the policy above and, for a role that lacks any of it, writes
`tier-access-<tiers>.json` with your partition, prefix and account filled
in and prints the `aws iam put-role-policy` command that attaches it. It
is the same policy; use it instead of editing the examples by hand. A
role created without this step stops `up` one to two hours in, on the
first action it lacks (the bundle store, then the load-balancing reads):
`check-account` finds all of them in one minute.

Hardening for sites where operators and admins are different people:
scope `ssm:StartSession` to the installation host's instance **and**
the `AWS-StartSSHSession` document. The document pin matters — it is
what keeps the plain SSM console shell (which lands as a sudo-capable
system user) out of non-admin hands, so nobody reaches root through
the side door:

```json
"Resource": ["arn:<partition>:ec2:<region>:<account>:instance/<installation-host-id>",
             "arn:<partition>:ssm:*::document/AWS-StartSSHSession"]
```

Note what is *absent*: no Kubernetes permissions appear in any of
these. Cluster authority is granted next.

## Step 3 — How the roles become cluster access

You create nothing here — this step explains what the platform's
terraform does with the ARNs you hand over, so your review is complete:

- Each admin role gets an **EKS access entry** associating the
  cluster-admin policy at cluster scope. This is the ONE cloud-level
  cluster grant in the whole design.
- Each operator and ceremony role gets an access entry that only
  injects a **Kubernetes group name**. Their actual rights are
  Kubernetes RBAC — the built-in `view`/`edit` roles plus the
  platform's documented additions — applied inside the cluster by the
  installer's step-down, and identical on any conformant cluster.
- Sessions run at the tier the command declares. Because a session is
  exactly one assumed role, holding the admin role in your directory
  grants nothing to a session opened under the operator role — tier
  separation is mechanical, not procedural.
- **Nobody configures role chaining.** People sign in to the AWS CLI as
  themselves (`aws sso login`); the installation tooling assumes the
  tier role its command declares (`up` → admin, day-to-day commands →
  operator, ceremonies → ceremony) from that sign-in, uses it for every
  cloud call the session makes, and records the human's own identity as
  the session name in CloudTrail. The role ARNs are recorded once per
  site (`cteraops configure-tf` writes them; the tooling asks once
  otherwise) and are names only — knowing an ARN grants nothing, the
  trust policy is the gate. Before anything is touched, the tooling
  proves the assumption and the role's discovery permission in seconds
  on the laptop, and names the exact missing trust or action when they
  fail.

## Step 4 — Service-linked roles (one-time, account-wide)

The first EKS cluster and the first node group ever created in an
account each auto-create an AWS **service-linked role**
(`AWSServiceRoleForAmazonEKS`, `AWSServiceRoleForAmazonEKSNodegroup`)
using the *caller's* permission. These are AWS-authored template roles:
fixed name, a trust only the AWS service can use, a policy the caller
cannot choose or extend.

The provisioner policy includes `iam:CreateServiceLinkedRole`
conditioned to exactly the two EKS service names (the reasoning is
documented beside the statement in the policy source). If your review
prefers even template-role creation stay out of the provisioner's
hands, pre-create both once with admin credentials and the statement
can be dropped:

```bash
aws iam create-service-linked-role --aws-service-name eks.amazonaws.com
aws iam create-service-linked-role --aws-service-name eks-nodegroup.amazonaws.com
```

An account that has ever run an EKS cluster already has them.

**A dual-network site** (prerequisite P-38 of the prerequisites document)
adds permissions to the same reviewed policies; they render only for such
a site. In the build policy: the VPC's second range, the private NAT
gateways, the routes and address lists, and the Transit Gateway
attachment, each fenced by the project tag, plus one statement that names
your one Transit Gateway by its id, in whichever account owns it, for
creating that attachment. Nothing is asked on the gateway itself: not its
route tables, associations or propagations, not accepting an attachment
or a share. The service-linked-role statement gains one more service
name, `transitgateway.amazonaws.com`: the first VPC attachment to a
Transit Gateway in an account makes AWS create
`AWSServiceRoleForVPCTransitGateway`. To keep that out of the
provisioner's hands, pre-create it once with admin credentials:

```bash
aws iam create-service-linked-role --aws-service-name transitgateway.amazonaws.com
```


## What to send to your CTERA installer

- The three tier role ARNs (admins required; operators/ceremony if
  split).
- The provisioner role ARN (or confirmation the deterministic default
  name was kept).
- The 12-digit account id and the region — the installer's answers
  file records the account, and every terraform run refuses to apply
  into any other account.

None of these are secrets — they are directory names, safe to email
and to keep in your own repository.

## Ongoing obligations

- Keep the tier trust policies current as people change — that is the
  entire joiner/leaver process for platform access.
- Do not attach additional permissions to the tier roles; anything the
  platform needs arrives through this guide or its updates.
- The tag namespace is the provisioner's fence: principals outside the
  platform should not stamp the platform's project tag onto unrelated
  resources (organizations that enforce tag governance with SCPs can
  pin the tag key to the provisioner).

## Troubleshooting

- **"Reaching the bundle store ... was refused"** or **"Uploading the
  bundle to ... was refused"** (or **"Uploading kubectl-... to the
  bundle store was refused"** at the host-provisioning step) — the
  tier role the step runs as does not name the bundle store in its
  access policy, or names it with a different prefix or account than
  the site's tfvars (step 2's two S3 statements, on every tier role).
  Correct the statements and re-run the step.
- **"cannot be assumed" on terraform init or apply** — the trust policy
  names a session ARN instead of the underlying role, the shell already
  runs as the provisioner (sign in as the trusted identity instead and
  let terraform assume the role), or the console running terraform is
  signed into a different account than intended (the plan-time account
  check names both accounts in its error).
- **"Cannot run at the <tier> tier: assuming <role> was refused for your
  sign-in"** (the tooling's own words, at the very first step) — the
  person is not in that tier role's trust policy yet; add their
  principal (the underlying role, never a session ARN) and retry.
- **"lacks ec2:DescribeInstances"** at the first step — the tier role
  exists and trusts the person, but the operator-access policy is not
  attached to it (step 2).
- **Gate-check "the session identity is not admitted by the cluster"**
  — the tier role has no EKS access entry; the reference terraform
  creates them from the principal ARNs it was given (check the
  `*_principal_arns` inputs name the same roles the site's `tierRoles`
  do).
- **Node group creation fails mentioning a service-linked role** — see
  step 4; the account is missing the EKS SLRs and the provisioner
  grant was dropped.

## Notes for CTERA engineering

The reference implementation of everything above is
`eks-reference-impl` (the roles this guide has the customer create are
deliberately NOT created by that terraform — they are pre-existing
customer IAM, like the Entra groups on Azure). The provisioner's
policy sources carry their own reasoning as template commentary and an
evidence log of every relaxation; keep both current when the policy
moves. The tier-principal prerequisite is P-03 in the AWS editions of
the customer documents (`customer-docs/prereqs-managed-aws.md` and
`prereqs-unmanaged-aws.md`, appendix A.3 — the same recipe as step 2,
pointing here for the full walkthrough), verified by the registry's
`iam-tier-roles` attest row; the engineer's own trust and channel
surface is P-29 (`installer-cloud-permissions-aws`). The channel
actions and the bundle-store statements in this guide are
lockstep-tested against those editions and against cteraops' AWS
provider (`tests/test_aws_customer_docs_lockstep.py`) — change all
three together.
