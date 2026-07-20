# 🟧 AWS **Verified Permissions** Terraform Module

> **Cedar-based fine-grained authorization as code** — policy store, schema, policy templates, static/template-linked policies, and Cognito/OIDC identity sources in one composite call. Built for the AWS provider **v6.x**.

![Terraform >= 1.12](https://img.shields.io/badge/Terraform-%3E%3D%201.12-7B42BC)
![aws 6.x](https://img.shields.io/badge/aws-6.x-FF9900)
![module v1.0.0](https://img.shields.io/badge/module-v1.0.0-1F6FEB)
![type=composite](https://img.shields.io/badge/type-composite-8957E5)
![resources=5](https://img.shields.io/badge/resources-5-2E7D32)

---

## 🧩 Overview

- 🔐 Creates an **`aws_verifiedpermissions_policy_store`** — the Cedar authorization
 container an application queries at runtime via `IsAuthorized`/`BatchIsAuthorized`.
- 📐 Attaches an optional **Cedar JSON schema** so policies are validated against real
 entity types and actions instead of accepted as opaque text.
- 📄 Manages **policy templates** (`?principal`/`?resource` parameterized Cedar) and both
 **static** and **template-linked policies** via `for_each` maps keyed by a stable name.
- 🪪 Wires **identity sources** — Cognito user pools or external OIDC IdPs — so
 authenticated tokens map to Cedar principal entities.
- 🚫 Never touches the runtime authorization call itself: this module manages the *model*,
 not request-time decisions.

> 💡 **Why it matters:** externalizing authorization logic into reviewable, schema-checked
> Cedar policies — instead of scattering `if user.role == "admin"` checks through
> application code — gives an auditable, centrally testable authorization boundary for
> PII-bearing applications, which is exactly the kind of control an regulatory examiner wants to
> see documented as code.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

```mermaid
flowchart LR
 IAMROLE["terraform-aws-iam-role"] --> VP["terraform-aws-verified-permissions"]
 COGNITO["terraform-aws-cognito"] --> VP
 OIDC["External OIDC IdP (not an module)"] --> VP
 VP --> IAMPOLICY["terraform-aws-iam-policy (scopes IsAuthorized* grants)"]
 VP --> APIGW["terraform-aws-api-gateway-v2 (Lambda authorizer calls IsAuthorized)"]
 VP --> APPCODE["Application code (runtime IsAuthorized / BatchIsAuthorized)"]

 style VP fill:#FF9900,color:#fff
```

---

## 🧬 What this module builds

```mermaid
flowchart TB
 STORE["aws_verifiedpermissions_policy_store.this (keystone)"]
 SCHEMA["aws_verifiedpermissions_schema.this (0..1, toggled for_each)"]
 TPL["aws_verifiedpermissions_policy_template.this (for_each policy_templates)"]
 POL["aws_verifiedpermissions_policy.this (for_each policies)"]
 IDS["aws_verifiedpermissions_identity_source.this (for_each identity_sources)"]

 STORE --> SCHEMA
 STORE --> TPL
 STORE --> POL
 STORE --> IDS
 SCHEMA -. depends_on.-> TPL
 SCHEMA -. depends_on.-> POL
 SCHEMA -. depends_on.-> IDS
 TPL -- "template key lookup" --> POL

 style STORE fill:#FF9900,color:#fff
```

---

## ✅ Provider / Versions

| Requirement | Version |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/aws` provider | `>= 6.0, < 7.0` |

No `provider {}` block in this module — the caller's root module configures the AWS
provider (region, credentials, `default_tags`) and this module inherits it.

---

## 🔑 Required IAM Permissions

| Action | Required for | Notes |
|---|---|---|
| `verifiedpermissions:CreatePolicyStore`, `GetPolicyStore`, `UpdatePolicyStore`, `DeletePolicyStore`, `ListPolicyStores` | Policy store lifecycle | — |
| `verifiedpermissions:TagResource`, `UntagResource`, `ListTagsForResource` | Policy store tagging | Only resource in this family with a `tags` argument |
| `verifiedpermissions:PutSchema`, `GetSchema` | Cedar schema lifecycle | No separate delete action — replaced/removed with the store |
| `verifiedpermissions:CreatePolicyTemplate`, `GetPolicyTemplate`, `UpdatePolicyTemplate`, `DeletePolicyTemplate`, `ListPolicyTemplates` | Policy template lifecycle | — |
| `verifiedpermissions:CreatePolicy`, `GetPolicy`, `UpdatePolicy`, `DeletePolicy`, `ListPolicies` | Policy lifecycle | Covers both static and template-linked policies |
| `verifiedpermissions:CreateIdentitySource`, `GetIdentitySource`, `UpdateIdentitySource`, `DeleteIdentitySource`, `ListIdentitySources` | Identity source lifecycle | — |

No service-linked role is auto-created by this service, and no `iam:PassRole` is required —
Verified Permissions has no execution-role concept. **Not** required by Terraform (these are
runtime-only, invoked by application code): `verifiedpermissions:IsAuthorized`,
`BatchIsAuthorized`, `IsAuthorizedWithToken`.

---

## 📋 AWS Prerequisites

- **No service-linked role** required.
- **`validation_mode = "STRICT"` requires a schema.** STRICT-mode validates every policy
 and policy template against the store's Cedar schema at write time. This module's
 `schema_definition` variable carries a cross-variable `validation {}` block that
 hard-fails `terraform plan` if you set `validation_mode = "STRICT"` without a schema.
- **Region:** Verified Permissions is regional; there is **no `us-east-1` global-service
 constraint** for this service (unlike CloudFront/WAFv2/ACM).
- **Quotas:** policy stores per account/Region, policies per store, policy templates per
 store, and identity sources per store all carry default service quotas — verify current
 limits in Service Quotas before authoring very large `for_each` maps.
- **Cognito prerequisite:** a `cognito_user_pool` identity source needs the user pool (and,
 for client-scoped token acceptance, an app client) to already exist — wire the ARN/ID from
 `terraform-aws-cognito`.

---

## 📁 Module Structure

```
terraform-aws-verified-permissions/
├── providers.tf # terraform + required_providers block; no provider {} block
├── variables.tf # description, validation_mode, deletion_protection, schema_definition,
│ # policy_templates, policies, identity_sources, tags
├── main.tf # 5 resources: policy_store (keystone), schema, policy_template,
│ # policy, identity_source — all for_each, no count
├── outputs.tf # id + arn (policy store) + child id/name maps + tags_all
├── README.md # this file
└── SCOPE.md # in/out-of-scope resources, IAM permissions, prerequisites, gotchas
```

---

## ⚙️ Quick Start

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description = "Authorization model for the claims-processing API"

  schema_definition = jsonencode({
    ClaimsApp = {
      entityTypes = {
        User  = {}
        Claim = {}
      }
      actions = {
        viewClaim    = { appliesTo = { principalTypes = ["User"], resourceTypes = ["Claim"] } }
        approveClaim = { appliesTo = { principalTypes = ["User"], resourceTypes = ["Claim"] } }
      }
    }
  })

  policies = {
    adjusters_can_view = {
      static = {
        statement   = "permit (principal, action == ClaimsApp::Action::\"viewClaim\", resource);"
        description = "Any authenticated principal may view a claim."
      }
    }
  }

  identity_sources = {
    cognito = {
      configuration = {
        cognito_user_pool = {
          user_pool_arn = module.cognito.arn
          client_ids    = [module.cognito.client_id]
        }
      }
    }
  }

  tags = {
    Environment = "prod"
    Application = "claims-processing"
  }
}
```

---

## 🔌 Cross-Module Contract

### Consumes

| Input | Type | Source module |
|---|---|---|
| `identity_sources[*].configuration.cognito_user_pool.user_pool_arn` | `string` | `terraform-aws-cognito` |
| `identity_sources[*].configuration.cognito_user_pool.client_ids` | `list(string)` | `terraform-aws-cognito` |
| `identity_sources[*].configuration.openid_connect.issuer` | `string` | External OIDC IdP (not an module) |

### Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Policy store ID | This module's own sub-resources; runtime `IsAuthorized` callers |
| `arn` | Policy store ARN (cross-resource reference type) | `terraform-aws-iam-policy` scoping `IsAuthorized*` grants |
| `policy_store_id` | Alias of `id` | Hand-authored sibling `aws_verifiedpermissions_*` resources outside this module |
| `tags_all` | Merged tags incl. provider `default_tags` | Governance/audit |
| `schema_id` / `schema_namespaces` | Attached schema's ID and declared namespaces, or `null` | Drift-detection / documentation tooling |
| `policy_template_ids` | Map of template key → `policy_template_id` | `policies[*].template_linked.policy_template_key` lookups |
| `policy_ids` | Map of policy key → `policy_id` | Audit trails |
| `identity_source_ids` | Map of identity-source key → `id` | Application configuration |

---

## 📚 Example Library

<details><summary><strong>1 · Minimal — STRICT mode with a schema (secure default)</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description = "Minimal Verified Permissions store"

  schema_definition = jsonencode({
    MyApp = {
      entityTypes = { User = {}, Document = {} }
      actions     = { view = {} }
    }
  })
}
```
</details>

<details><summary><strong>2 · Static policy</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "Static-policy example"
  schema_definition = jsonencode({ MyApp = { entityTypes = { User = {}, Document = {} }, actions = { view = {} } } })

  policies = {
    everyone_can_view = {
      static = {
        statement   = "permit (principal, action == MyApp::Action::\"view\", resource);"
        description = "Any authenticated principal may view any document."
      }
    }
  }
}
```
</details>

<details><summary><strong>3 · Policy template + template-linked policy</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "Template-linked example"
  schema_definition = jsonencode({ MyApp = { entityTypes = { User = {}, Document = {} }, actions = { edit = {} } } })

  policy_templates = {
    owner_can_edit = {
      statement   = "permit (principal in ?principal, action == MyApp::Action::\"edit\", resource == ?resource);"
      description = "Grants edit to a specific principal on a specific resource."
    }
  }

  policies = {
    alice_can_edit_doc_42 = {
      template_linked = {
        policy_template_key = "owner_can_edit"
        principal = {
          entity_id   = "alice"
          entity_type = "MyApp::User"
        }
        resource = {
          entity_id   = "doc-42"
          entity_type = "MyApp::Document"
        }
      }
    }
  }
}
```
</details>

<details><summary><strong>4 · Cognito user pool identity source</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "Cognito-backed store"
  schema_definition = jsonencode({ MyApp = { entityTypes = { User = {} }, actions = {} } })

  identity_sources = {
    web_app = {
      principal_entity_type = "MyApp::User"
      configuration = {
        cognito_user_pool = {
          user_pool_arn = module.cognito.arn
          client_ids    = [module.cognito.client_id]
          group_configuration = {
            group_entity_type = "MyApp::UserGroup"
          }
        }
      }
    }
  }
}
```
</details>

<details><summary><strong>5 · External OIDC identity source (access-token flow)</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "External IdP identity source"
  schema_definition = jsonencode({ MyApp = { entityTypes = { User = {} }, actions = {} } })

  identity_sources = {
    okta = {
      principal_entity_type = "MyApp::User"
      configuration = {
        openid_connect = {
          issuer           = "https://example.okta.com/oauth2/default"
          entity_id_prefix = "Okta"
          token_selection = {
            access_token_only = {
              audiences          = ["api://claims-processing"]
              principal_id_claim = "sub"
            }
          }
        }
      }
    }
  }
}
```
</details>

<details><summary><strong>6 · External OIDC identity source (identity-token flow + group mapping)</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "External IdP with group claim mapping"
  schema_definition = jsonencode({ MyApp = { entityTypes = { User = {}, UserGroup = {} }, actions = {} } })

  identity_sources = {
    azure_ad = {
      configuration = {
        openid_connect = {
          issuer = "https://login.microsoftonline.com/<tenant-id>/v2.0"
          token_selection = {
            identity_token_only = {
              client_ids         = ["<application-client-id>"]
              principal_id_claim = "oid"
            }
          }
          group_configuration = {
            group_claim       = "groups"
            group_entity_type = "MyApp::UserGroup"
          }
        }
      }
    }
  }
}
```
</details>

<details><summary><strong>7 · `tags` — merges with provider `default_tags`</strong></summary>

```hcl
# Root module provider block:
# provider "aws" {
# default_tags {
# tags = { CostCenter = "shared-platform", ManagedBy = "terraform" }
# }
# }

module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "Tagged store"
  schema_definition = jsonencode({ MyApp = { entityTypes = {}, actions = {} } })

  tags = {
    Application = "claims-processing"
    Owner       = "platform-team"
    # CostCenter/ManagedBy come from provider default_tags; resource tags win on
    # key conflict. Inspect module.authz.tags_all to see the merged result.
  }
}
```
</details>

<details><summary><strong>8 · Secure-by-default opt-out — OFF validation mode (discouraged)</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description = "Unvalidated store — requires a documented exception"

  # SECURE DEFAULT RELAXED: validation_mode defaults to "STRICT" and requires a
  # schema_definition. Setting "OFF" disables all schema validation and no
  # longer requires schema_definition. Do not do this for PII-bearing
  # applications without a documented, approved exception.
  validation_mode = "OFF"
}
```
</details>

<details><summary><strong>9 · Secure-by-default opt-out — deletion protection disabled (ephemeral/dev)</strong></summary>

```hcl
module "authz_dev" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "Ephemeral dev/test store"
  schema_definition = jsonencode({ MyApp = { entityTypes = {}, actions = {} } })

  # SECURE DEFAULT RELAXED: deletion_protection defaults to "ENABLED". Dev/test
  # stores that are destroyed/recreated routinely can relax this.
  deletion_protection = "DISABLED"
}
```
</details>

<details><summary><strong>10 · `for_each` pattern — multiple policies and templates in one call</strong></summary>

```hcl
locals {
  view_only_users = ["alice", "bob", "carol"]
}

module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "for_each pattern"
  schema_definition = jsonencode({ MyApp = { entityTypes = { User = {}, Document = {} }, actions = { view = {} } } })

  policy_templates = {
    can_view = {
      statement = "permit (principal == ?principal, action == MyApp::Action::\"view\", resource in ?resource);"
    }
  }

  policies = {
    for user in local.view_only_users : "grant_${user}_view" => {
      template_linked = {
        policy_template_key = "can_view"
        principal = {
          entity_id   = user
          entity_type = "MyApp::User"
        }
        resource = {
          entity_id   = "all-documents"
          entity_type = "MyApp::Document"
        }
      }
    }
  }
}
```
</details>

<details><summary><strong>11 · `import` block — bring an existing policy store under management</strong></summary>

```hcl
import {
  to = module.authz.aws_verifiedpermissions_policy_store.this
  id = "DxQg2j8xvXJQ1tQCYNWj9T"
}
```
</details>

<details><summary><strong>12 · Multiple identity sources on one store (Cognito + external OIDC side by side)</strong></summary>

```hcl
module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description       = "Hybrid identity sources"
  schema_definition = jsonencode({ MyApp = { entityTypes = { User = {} }, actions = {} } })

  identity_sources = {
    internal_staff = {
      configuration = {
        cognito_user_pool = {
          user_pool_arn = module.cognito.arn
        }
      }
    }
    partner_org = {
      configuration = {
        openid_connect = {
          issuer = "https://partner-idp.example.com"
          token_selection = {
            access_token_only = { principal_id_claim = "sub" }
          }
        }
      }
    }
  }
}
```
</details>

<details><summary><strong>13 · End-to-end composition — Cognito + Verified Permissions + application IAM policy</strong></summary>

```hcl
module "cognito" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-cognito?ref=v1.0.0"

  user_pool_name = "claims-app-users"
  #... user pool + client configuration...
}

module "authz" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-verified-permissions?ref=v1.0.0"

  description = "Claims-processing authorization model"

  schema_definition = jsonencode({
    ClaimsApp = {
      entityTypes = {
        User      = { memberOfTypes = ["UserGroup"] }
        UserGroup = {}
        Claim     = {}
      }
      actions = {
        viewClaim    = { appliesTo = { principalTypes = ["User"], resourceTypes = ["Claim"] } }
        approveClaim = { appliesTo = { principalTypes = ["User"], resourceTypes = ["Claim"] } }
      }
    }
  })

  policy_templates = {
    adjuster_can_approve = {
      statement = "permit (principal in ?principal, action == ClaimsApp::Action::\"approveClaim\", resource == ?resource);"
    }
  }

  policies = {
    all_users_can_view = {
      static = {
        statement = "permit (principal, action == ClaimsApp::Action::\"viewClaim\", resource);"
      }
    }
  }

  identity_sources = {
    web_app = {
      principal_entity_type = "ClaimsApp::User"
      configuration = {
        cognito_user_pool = {
          user_pool_arn = module.cognito.arn
          client_ids    = [module.cognito.client_id]
          group_configuration = {
            group_entity_type = "ClaimsApp::UserGroup"
          }
        }
      }
    }
  }

  tags = {
    Application = "claims-processing"
    Environment = "prod"
  }
}

module "authz_caller_policy" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-iam-policy?ref=v1.0.0"

  description = "Allows the claims API's execution role to call IsAuthorized"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["verifiedpermissions:IsAuthorized", "verifiedpermissions:BatchIsAuthorized"]
      Resource = module.authz.arn
    }]
  })
}
```
</details>

---

## 📥 Inputs

**Core**
- `description` *(string, optional, default `null`)* — policy store description. There is
 no `name` variable — the resource has no name argument at all.

**Validation & lifecycle**
- `validation_mode` *(string, optional, default `"STRICT"`)* — `"STRICT"` or `"OFF"`.
- `deletion_protection` *(string, optional, default `"ENABLED"`)* — `"ENABLED"` or `"DISABLED"`.
- `schema_definition` *(string, optional, default `null`)* — Cedar JSON schema; required
 when `validation_mode = "STRICT"` (enforced by variable validation).

**Policy collections**
- `policy_templates` *(map(object), optional, default `{}`)* — Cedar templates keyed by name.
- `policies` *(map(object), optional, default `{}`)* — static or template-linked policies
 keyed by name; exactly one of `static`/`template_linked` per entry.
- `identity_sources` *(map(object), optional, default `{}`)* — Cognito or OIDC identity
 sources keyed by name; exactly one of `configuration.cognito_user_pool`/
 `configuration.openid_connect` per entry.

**Tagging**
- `tags` *(map(string), optional, default `{}`)* — applies **only** to the policy store;
 no other resource in this family accepts tags.

---

## 🧾 Outputs

- `id` — policy store ID.
- `arn` — policy store ARN (sensitive: no; this is the only ARN emitted anywhere in this module).
- `policy_store_id` — alias of `id`.
- `deletion_protection` — current `ENABLED`/`DISABLED` state.
- `schema_id` / `schema_namespaces` — `null` when `schema_definition` is unset (conditionally present via `try`).
- `policy_template_ids` — map, key → `policy_template_id`.
- `policy_ids` — map, key → `policy_id`.
- `identity_source_ids` — map, key → `id` (see Architecture Notes — the docs page names this attribute incorrectly).
- `tags_all` — merged tags including provider `default_tags`.

No output in this module is `sensitive = true` — Verified Permissions emits no secrets,
keys, or credentials.

---

## 🧠 Architecture Notes

- **ID/ARN formats:** policy store IDs look like `DxQg2j8xvXJQ1tQCYNWj9T`; the ARN is
 `arn:aws:verifiedpermissions::<account-id>:policy-store/<policy_store_id>`. Policies,
 templates, the schema, and identity sources are identified by IDs scoped to their policy
 store (e.g. import uses `policy_store_id:policy_template_id` / `policy_id,policy_store_id`
 / `policy_store_id:identity_source_id` compound keys) — **none of them have an ARN**.
- **No `name` on the policy store** — force-new is moot since there's no mutable-identity
 field to force a recreate on; every argument (`validation_settings.mode`,
 `deletion_protection`, `description`, `tags`) is updatable in place.
- **`tags` ↔ `tags_all` ↔ provider `default_tags`:** only the policy store has this pair;
 resource-level `tags` wins over provider `default_tags` on key conflict, same as every
 other module in this library.
- **No eventual-consistency quirks observed** in the schema — Verified Permissions'
 Terraform resources are direct CRUD wrappers with no async provisioning state machine
 (unlike, say, ACM validation or RDS snapshots).
- **Destroy ordering:** deleting a policy store while `deletion_protection = "ENABLED"`
 fails the API call; Terraform will report an error rather than silently succeeding. Set
 `deletion_protection = "DISABLED"` (via a prior `apply`) before a planned destroy.
- **No `us-east-1` global-resource requirement** — Verified Permissions is a standard
 regional service.
- **Documentation bug on `aws_verifiedpermissions_identity_source`:** the HashiCorp
 registry page's Attribute Reference lists `policy_id` as the resource's computed
 attribute — this is a copy-paste artifact from the `aws_verifiedpermissions_policy` page.
 The live v6.54.0 provider schema (`terraform providers schema -json`) confirms
 identity_source exports only `id`. This module's `identity_source_ids` output uses `.id`
 accordingly; don't "fix" it to `.policy_id` based on the docs page without re-checking
 the schema JSON yourself.

---

## 🧱 Design Principles

- **Schema validation is on by default.** `validation_mode = "STRICT"` (opt-out: set it to
 `"OFF"`, discouraged for PII-bearing authorization models).
- **A STRICT store without a schema is refused at plan time**, not silently accepted —
 variable validation enforces `schema_definition != null` whenever `validation_mode =
 "STRICT"` (opt-out: switch to `"OFF"` if you accept the risk).
- **Deletion protection is on by default.** `deletion_protection = "ENABLED"` (opt-out: set
 `"DISABLED"` for ephemeral/dev stores).
- **Deeply-typed, provider-mirroring schemas** for `policies` and `identity_sources` —
 `static`/`template_linked` and `cognito_user_pool`/`openid_connect` are modeled as nested
 `object` types matching the real Cedar/API nesting, not a flattened shorthand, so a
 caller's typo produces a precise type error at plan time.
- **Cross-field "exactly one of" constraints enforced with `validation {}`** where the
 type system alone can't express them: `static` xor `template_linked` per policy;
 `cognito_user_pool` xor `openid_connect` per identity source; `access_token_only` xor
 `identity_token_only` per OIDC token selection.
- **No invented surface.** No `region`, `vpc_id`, or `kms_key_arn` variables — none of the
 five resources in this family accept them, and this module does not fabricate inputs the
 API would reject.

---

## 🚀 Runbook

```powershell
cd terraform-aws-verified-permissions
terraform init -backend=false
terraform validate
terraform fmt -check
```

> ⚠️ Pin the module source with `?ref=v1.0.0` — never a branch — so a caller's plan is
> reproducible.

`terraform plan`/`apply` additionally require valid AWS credentials (profile, SSO session,
or OIDC-federated role) and a configured region — set at the caller's provider block, never
inside this module.

```powershell
terraform plan
terraform apply
terraform output
```

---

## 🧪 Testing

- `terraform init -backend=false` / `validate` / `fmt -check` are the mandatory offline
 gate for this module and were run clean before commit.
- `tflint` (AWS ruleset) and `checkov` run via the shared
 `C:\GitHubCode\Scripts\validate_all_modules.ps1` harness, alongside every other
 `terraform-aws-*` module.
- No `terraform apply` is performed as part of authoring — an accountable human runs
 `apply` in a non-production account with a least-privilege role.

---

## 💬 Example Output

```
$ terraform apply

Plan: 4 to add, 0 to change, 0 to destroy.
 + aws_verifiedpermissions_policy_store.this
 + aws_verifiedpermissions_schema.this["this"]
 + aws_verifiedpermissions_policy.this["adjusters_can_view"]
 + aws_verifiedpermissions_identity_source.this["cognito"]

Outputs:

id = "DxQg2j8xvXJQ1tQCYNWj9T"
arn = "arn:aws:verifiedpermissions::111122223333:policy-store/DxQg2j8xvXJQ1tQCYNWj9T"
policy_ids = {
 "adjusters_can_view" = "SP1a2B3c4D5e6F7g8H9i0J"
}
identity_source_ids = {
 "cognito" = "IS1a2B3c4D5e6F7g8H9i0J"
}
```

---

## 🔍 Troubleshooting

- **Tag drift from `default_tags` overlap** — if a key exists in both the caller's
 `provider.default_tags` block and this module's `tags` variable, the resource-level value
 wins; a perpetual diff usually means the two disagree on the literal string value.
 Inspect `tags_all` to see the merged, authoritative result.
- **Credential-chain failures** (`NoCredentialProviders`, `ExpiredToken`) — this module
 never handles credentials; verify `AWS_PROFILE`/SSO session/OIDC role assumption at the
 caller's provider block, not inside this module.
- **No region errors expected** — Verified Permissions has no `us-east-1` global-resource
 requirement, unlike CloudFront/WAFv2/ACM. If you see a region-related failure, check the
 caller's provider configuration, not this module.
- **`AccessDeniedException` on apply** — cross-check the executing role against the
 `## Required IAM permissions` table above; the most commonly missed action is
 `verifiedpermissions:PutSchema` (needed even on the *first* apply if `schema_definition`
 is set) or `verifiedpermissions:TagResource` (needed whenever `tags` is non-empty).
- **`ValidationException: schema is required for STRICT mode`-style API errors** — this
 should be caught before `apply` by this module's own variable validation
 (`validation_mode = "STRICT"` requires `schema_definition`); if you see it anyway, confirm
 you're on the version of this module that carries that validation block.
- **Destroy fails with a deletion-protection error** — `deletion_protection` defaults to
 `"ENABLED"`. Apply a change setting it to `"DISABLED"` first, then destroy.
- **Template-linked policy plan fails with a "required field is null" error on
 `policy_template_id`** — the `template_linked.policy_template_key` value doesn't match any
 key in `policy_templates`; the module's `try` wrapper turns a bad lookup into this clean
 type error rather than an opaque index-out-of-range crash. Check for typos in the template
 key.

---

## 🔗 Related Docs

- Terraform Registry: `hashicorp/aws` — `verifiedpermissions_policy_store` resource reference
- Terraform Registry: `hashicorp/aws` — `verifiedpermissions_policy` resource reference
- Terraform Registry: `hashicorp/aws` — `verifiedpermissions_policy_template` resource reference
- Terraform Registry: `hashicorp/aws` — `verifiedpermissions_identity_source` resource reference
- Terraform Registry: `hashicorp/aws` — `verifiedpermissions_schema` resource reference
- AWS Documentation: Amazon Verified Permissions User Guide — Cedar policy language reference
- AWS Documentation: Amazon Verified Permissions — schema and validation modes

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
