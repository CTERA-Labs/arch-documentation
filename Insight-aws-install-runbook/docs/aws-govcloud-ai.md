# AI on AWS GovCloud: Claude on Amazon Bedrock

**Audience:** the customer's cloud team and the engineer installing the
site. Start a week ahead: model access is a **lead-time** item (Part 0 of
[install-aws.md](install-aws.md), rows 0.1 and 0.9).

The platform's AI services (chat, reports) need a route to a model. A site
without one starts, and then the first tenant's verification fails the AI
check: on the GovCloud install the route was `none`, the tenant could not
reach `api.anthropic.com`, and the check failed. Since then `cteraops init`
refuses a site with no AI route (`--allow-no-ai` accepts it knowingly), and
`cteraops tenant apply` warns when the site declares none.

## Two ways to give the platform a model

| | AI endpoint | Claude on Amazon Bedrock |
|---|---|---|
| What | An HTTPS endpoint of your AI service (or the public API) | The model service of AWS, in your own account |
| Route | A door: `route/nat` (the narrowed NAT door), `route/customer` (your network reaches it) or a proxy | The private `bedrock-runtime` and `sts` interface endpoints inside the VPC; **no internet door** |
| Secret | The API key, asked by `up` and held in your secret manager | None: the site role is assumed with the service account's token |
| GovCloud | The endpoint must be reachable from the GovCloud network; the public API is usually not allowed | The usual choice |

A site may offer both; each tenant chooses its models in its tenant file
(`bedrock/...` models call with the site role, `anthropic/...` and
`openai/...` models call the endpoint and need the key).

## GovCloud and Bedrock: what to settle first

1. **Model access, in two accounts, days before the install.**
   Anthropic models on Bedrock must be enabled before anything can call
   them, and in GovCloud that happens twice: **first** in the standard
   (commercial) account your GovCloud account is linked to, by making one
   call to each model (in `us-east-1` or `us-west-2`); **then** on the
   **Model access** page of the Bedrock console in `us-gov-west-1`, with
   Anthropic's use-case form. `check-account` cannot see either, so it
   prints a standing reminder (`bedrock model access`). It takes days. Do
   both before the install day; do not discover them at the first
   tenant.
2. **Models and profiles.** The site calls **system inference profiles** of the
   region's geography, by default Claude Sonnet 5.5 and Claude Haiku 5.5:
   `us-gov.` profiles in GovCloud. A call by a model's own id fails there,
   and there is no global profile. Each profile routes between
   `us-gov-west-1` and `us-gov-east-1`, and the role's grants cover the
   profiles and the models behind them in both regions.
3. **The private endpoints.** The VPC needs `bedrock-runtime` and `sts`
   interface endpoints with private DNS. The reference Terraform builds them
   when `bedrock = true`; a VPC you bring must provide them.
4. **The partition.** The site role is in the `aws-us-gov` partition
   (`arn:aws-us-gov:...`).

## What the tools check

| Where | Check |
|---|---|
| `cteraops init` / `configure-tf` | The AI route: refused when `none` and no Bedrock, unless `--allow-no-ai`; with Bedrock, the inference profile ids are proposed for the region's geography |
| `cteraops check-account` | `AI route` row: the route; with Bedrock, a `bedrock profiles` row (WARN naming any approved profile the region does not list), and in GovCloud the standing `bedrock model access` reminder for the two accounts |
| `cteraops up`, `preflight-platform` | The names `bedrock-runtime` and `sts` resolve inside the network and the canary pod reaches `bedrock-runtime` on 443 |
| Bootstrap | The site role's short call to each approved profile |
| `cteraops tenant apply` | A warning when the infrastructure declares no AI route at all |

## When it does not work

| Symptom | Cause and fix |
|---|---|
| `check-account` `bedrock profiles` names a missing profile | Model access is not enabled in this account and region for that model. Enable it (section 1, both accounts) |
| `AccessDeniedException` on a Bedrock call | The model is not enabled for the account, or the profile is not one of the approved ones |
| The readiness check cannot resolve `bedrock-runtime` | The interface endpoint or its private DNS is missing (the VPC you bring) |
| The tenant's AI check fails on `api.anthropic.com` | The tenant's models call the endpoint and the site has no door to it. Name only `bedrock/...` models in the tenant's model lists, or add the route |
| `tenant apply` warns about no AI route | The site was built with no AI route. Add one (a platform apply and a new installation host), or tell the customer the AI features are off |

Prerequisite detail and the policy the site role carries:
[prereqs-managed-aws.md](prereqs-managed-aws.md) (P-18, P-28, P-33 and
Appendix A.8).
