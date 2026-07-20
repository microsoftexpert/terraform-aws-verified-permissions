# terraform-aws-verified-permissions — SCOPE

Composite module for **AWS Verified Permissions** — a managed Cedar-policy authorization
service. It provisions the **policy store** (the keystone container for an application's
authorization model), an optional **Cedar schema** attached to that store, and the three
collections that hang off it: **policy templates**, **policies** (static or template-linked),
and **identity sources** (Cognito user pool or external OIDC IdP) that let Verified
Permissions map authenticated tokens to Cedar principals.

- **Module type:** Composite
- **Primary resource (keystone):** `aws_verifiedpermissions_policy_store.this`

> **Runtime vs. authoring boundary:** this module manages the **policy store and its
> policies** — the authorization *model*. It never calls the data-plane `IsAuthorized` /
> `BatchIsAuthorized` / `IsAuthorizedWithToken` APIs; those are invoked by application code
> at request time, long after `terraform apply`. Terraform's job ends at "the right policies
> exist in the store," not "this request is allowed."

## In-scope resources

- `aws_verifiedpermissions_policy_store` — keystone; the Cedar authorization container
- `aws_verifiedpermissions_schema` — singleton Cedar JSON schema attached to the store
- `aws_verifiedpermissions_policy_template` — reusable parameterized Cedar statements (`for_each`)
- `aws_verifiedpermissions_policy` — static or template-linked Cedar policies (`for_each`)
- `aws_verifiedpermissions_identity_source` — Cognito/OIDC token-to-principal mapping (`for_each`)

## Out-of-scope resources (consumed by reference)

- `aws_cognito_user_pool` / `aws_cognito_user_pool_client` — referenced by ARN/ID from
  `terraform-aws-cognito`; this module never creates a user pool
- External OIDC identity providers — referenced by issuer URL only; the IdP itself
  (e.g. an Azure AD / Okta tenant) is out of scope
- Application/service IAM roles that call `verifiedpermissions:IsAuthorized*` at runtime —
  referenced by ARN only, created by `terraform-aws-iam-role`

## Consumes

| Input | Type | Source module |
|---|---|---|
| `identity_sources[*].configuration.cognito_user_pool.user_pool_arn` | `string` (Cognito user pool ARN) | `terraform-aws-cognito` |
| `identity_sources[*].configuration.cognito_user_pool.client_ids` | `list(string)` (Cognito app client IDs) | `terraform-aws-cognito` |
| `identity_sources[*].configuration.openid_connect.issuer` | `string` (external OIDC issuer URL) | External IdP (not a Casey's module) |

> No `vpc_id` / `kms_key_arn` / `certificate_arn` inputs — Verified Permissions has no VPC
> attachment surface, and none of the five resources in this family expose a
> customer-managed-KMS argument (AWS manages encryption at rest internally; see Provider
> gotchas). This is a genuinely credential-and-network-free composite.

## Required IAM permissions

| Action | Required for |
|---|---|
| `verifiedpermissions:CreatePolicyStore`, `GetPolicyStore`, `UpdatePolicyStore`, `DeletePolicyStore`, `ListPolicyStores` | Policy store lifecycle |
| `verifiedpermissions:TagResource`, `UntagResource`, `ListTagsForResource` | Policy store tagging (the only in-scope resource that supports tags) |
| `verifiedpermissions:PutSchema`, `GetSchema` | Cedar schema lifecycle (no separate delete action — schema is removed by deleting/replacing, or is torn down implicitly when the store is deleted) |
| `verifiedpermissions:CreatePolicyTemplate`, `GetPolicyTemplate`, `UpdatePolicyTemplate`, `DeletePolicyTemplate`, `ListPolicyTemplates` | Policy template lifecycle |
| `verifiedpermissions:CreatePolicy`, `GetPolicy`, `UpdatePolicy`, `DeletePolicy`, `ListPolicies` | Policy lifecycle (static and template-linked) |
| `verifiedpermissions:CreateIdentitySource`, `GetIdentitySource`, `UpdateIdentitySource`, `DeleteIdentitySource`, `ListIdentitySources` | Identity source lifecycle |

No `iam:PassRole` is required — Verified Permissions has no execution-role concept; it is a
pure API-driven authorization data plane. **Not** required by this module (runtime-only,
invoked by application code, never by Terraform): `verifiedpermissions:IsAuthorized`,
`BatchIsAuthorized`, `IsAuthorizedWithToken`.

## AWS Prerequisites

- **No service-linked role** is required for Verified Permissions.
- **`validation_settings.mode = STRICT` requires a schema.** In STRICT mode, Verified
  Permissions validates every policy and policy template against the store's Cedar schema
  at write time — policies referencing undefined entity types or actions are rejected
  before they ever reach the store. If no schema is attached, STRICT-mode policy writes
  either fail or validate against an effectively empty type universe. This module enforces
  the ordering with a variable-level cross-check (see `variables.tf`) and a `depends_on`
  from every policy/template/identity-source resource to the schema resource.
- **Region:** Verified Permissions is a regional (non-global) service; no `us-east-1`
  constraint applies. Standard provider-inheritance region model.
- **Quotas:** default service quotas include (subject to change — verify in-account via
  Service Quotas before scaling): policy stores per account/Region, policies per store,
  policy templates per store, identity sources per store. High-volume authorization
  workloads should confirm current limits before large `for_each` maps.
- **Cognito prerequisite:** a `cognito_user_pool` identity source requires the user pool
  and (for OAuth-token flows) an app client to already exist — wire from `terraform-aws-cognito`.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Policy store ID (e.g. `DxQg2j8xvXJQ1tQCYNWj9T`) | `identity_sources`/`policies`/`policy_templates`/`schema` sub-resources within this module; application IAM policies scoping `verifiedpermissions:IsAuthorized` to this store's ARN |
| `arn` | Policy store ARN — cross-resource reference type | `terraform-aws-iam-policy` (scoping `IsAuthorized*` grants), CloudTrail/audit tooling |
| `policy_store_id` | Alias of `id`, named for direct use in sibling `policy_store_id` arguments | Callers wiring a second, hand-authored `aws_verifiedpermissions_*` resource outside this module |
| `tags_all` | All tags on the policy store, incl. provider `default_tags` | Governance/audit |
| `schema_id` | ID of the attached schema, or `null` if `schema_definition` is unset | Diagnostic / drift-detection tooling |
| `schema_namespaces` | Cedar namespaces declared by the schema, or `null` | Documentation of the authorization model's entity namespaces |
| `policy_template_ids` | Map of template key → `policy_template_id` | `policies[*].template_linked.policy_template_key` lookups elsewhere in the caller's config |
| `policy_ids` | Map of policy key → `policy_id` | Audit trails, drift-detection tooling |
| `identity_source_ids` | Map of identity-source key → `id` | Application configuration that must reference a specific identity source |

> **Not emitted, by schema, not by omission:** `arn` on `policy`, `policy_template`,
> `schema`, or `identity_source` — none of those four resources expose an ARN attribute in
> the v6.54.0 schema (confirmed via `terraform providers schema -json`, not just the docs).
> Only the policy store itself has an ARN.

## Provider gotchas

- **`aws_verifiedpermissions_identity_source` docs have a copy-paste bug.** The rendered
  HashiCorp docs page lists the resource's sole computed attribute as `policy_id` (clearly
  copied from the `aws_verifiedpermissions_policy` page). The live v6.54.0 schema
  (`terraform providers schema -json`) shows identity_source exports **only `id`** — there
  is no `identity_source_id` or `policy_id` attribute on this resource. This module outputs
  `.id` for identity sources; do not trust the docs page's attribute reference for this
  resource without cross-checking the schema JSON.
- **No `name` argument on the policy store.** Unlike almost every other AWS resource in
  this library, `aws_verifiedpermissions_policy_store` has no `name`/`identifier` argument
  at all — it is identified purely by the AWS-generated `policy_store_id`. `variables.tf`
  therefore opens with `description`, not a name, per this module suite's ordering rule's own
  allowance for keystones with no natural identity argument.
- **No customer-managed KMS option anywhere in this resource family.** Verified Permissions
  encrypts data at rest with an AWS-owned key; there is no `kms_key_id`/`kms_key_arn`
  argument on any of the five resources. This is a genuine service limitation, not a module
  gap — document it plainly rather than fabricating an encryption variable the API would
  reject.
- **Only the policy store supports `tags`.** `policy`, `policy_template`, `schema`, and
  `identity_source` have no `tags` argument in the schema. The module's single `tags`
  variable therefore flows to exactly one resource (`aws_verifiedpermissions_policy_store.this`);
  this is documented explicitly so callers do not expect tags to propagate to policies.
- **No `timeouts` block on any of the five resources.** None of the five resource schemas
  declare a customizable `timeouts` block in v6.54.0 (confirmed via schema JSON) — following
  the same precedent already established by `terraform-aws-iam-policy` (whose `aws_iam_policy`
  resource likewise has no timeouts block), this module omits the `timeouts` variable
  entirely rather than adding a no-op passthrough.
- **`definition` on `aws_verifiedpermissions_policy` is exactly-one-of.** `static` and
  `template_linked` are both schema-optional blocks, but the API requires exactly one to be
  set. The module enforces this with a variable `validation {}` block (XOR), not just a
  provider-side runtime error.
- **`token_selection` on an OIDC identity source is exactly-one-of.** `access_token_only`
  and `identity_token_only` are both schema-optional, but exactly one must be set per the
  API. Enforced the same way — a variable-level XOR validation, not a bare provider error.
- **STRICT-mode ordering.** Because `policy`, `policy_template`, and `identity_source`
  resources don't reference the schema resource's attributes directly, Terraform has no
  natural dependency edge forcing the schema to be written first. The module adds an
  explicit `depends_on = [aws_verifiedpermissions_schema.this]` to all three collections so
  a first-apply with `validation_mode = STRICT` and a non-null `schema_definition` doesn't
  race the schema write.
- **Template-linked policies reference templates by Terraform map key, not raw ID.** The
  `policies[*].template_linked.policy_template_key` field is a lookup key into
  `var.policy_templates`, resolved in `main.tf` via
  `aws_verifiedpermissions_policy_template.this[...].policy_template_id` (wrapped in `try()`
  so a typo'd key surfaces as a clean `null`-required-field plan error rather than an opaque
  "index does not exist" crash).
- **`aws_verifiedpermissions_schema` is modeled as a toggled `for_each`, not `count`.** To
  stay consistent with this library's "child collections use `for_each`, never `count`"
  rule even for a true singleton, the schema resource uses
  `for_each = var.schema_definition != null ? { this = var.schema_definition } : {}`
  rather than a `count` expression.

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Schema validation | `validation_mode = "STRICT"` — policies/templates are rejected at write time if they reference undefined entity types or actions | `validation_mode = "OFF"` (discouraged — a regulated FI's authorization policies should be schema-checked, not permissively accepted) |
| Store deletion safety | `deletion_protection = "ENABLED"` — the policy store cannot be deleted while protection is on | `deletion_protection = "DISABLED"` |
| STRICT-without-schema footgun | Variable-level `validation {}` block **hard-fails `terraform plan`** if `validation_mode = "STRICT"` and `schema_definition` is null | Set `validation_mode = "OFF"` if you genuinely want an unvalidated store (not recommended) |

## Design decisions

- **One composite owns the full authorization model** — store, schema, templates,
  policies, and identity sources — so a single module call produces a complete,
  schema-validated Cedar authorization surface rather than five hand-wired resources with
  no enforced ordering.
- **Deeply-typed `policies`/`identity_sources` schemas mirror the provider's actual nested
  block structure** (`static{description,statement}` / `template_linked{policy_template_id,
  principal{entity_id,entity_type},resource{entity_id,entity_type}}` for policies;
  `configuration{cognito_user_pool{...}|openid_connect{token_selection{...},
  group_configuration{...}}}` for identity sources) rather than a flattened shorthand, per
  the house typing rule that a caller's type error should point at the exact malformed
  path. Cross-field "exactly one of" constraints that the type system can't express
  (`static` vs `template_linked`; `access_token_only` vs `identity_token_only`) are enforced
  with `validation {}` blocks instead.
- **No `region` variable** — Verified Permissions is regional with no us-east-1 coupling;
  provider inheritance is sufficient.
- **No `vpc_id`/`kms_key_arn` variables** — genuinely not applicable to this resource
  family; adding them would be inventing surface the API doesn't accept.
