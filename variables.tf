###############################################################################
# Identity
#
# aws_verifiedpermissions_policy_store has no name/identifier argument at all —
# it is identified purely by the AWS-generated policy_store_id. description is
# therefore the first variable, per this module suite's ordering rule's own allowance
# for keystones with no natural identity argument.
###############################################################################

variable "description" {
 description = <<EOT
Human-readable description of the policy store's purpose (e.g. "Authorization
model for the claims-processing API"). Optional — leave null for no description.
EOT
 type = string
 default = null
}

###############################################################################
# Required arguments
###############################################################################

variable "validation_mode" {
 description = <<EOT
Validation mode for the policy store's Cedar schema enforcement. SECURE DEFAULT:
"STRICT" — every policy and policy template written to this store is validated
against schema_definition at write time, and is rejected if it references an
undefined entity type or action. "OFF" disables schema validation entirely and
is discouraged for a regulated FI's authorization policies; use it only with a
documented exception. Valid values: "STRICT", "OFF".
EOT
 type = string
 default = "STRICT"

 validation {
 condition = contains(["STRICT", "OFF"], var.validation_mode)
 error_message = "validation_mode must be one of: STRICT, OFF."
 }
}

variable "deletion_protection" {
 description = <<EOT
Whether the policy store can be deleted. SECURE DEFAULT: "ENABLED" — the store
(and every policy/template/identity source in it) cannot be destroyed until this
is explicitly relaxed, guarding against an accidental terraform destroy wiping
out an application's entire authorization model. Set "DISABLED" to allow normal
destroy/recreate (e.g. ephemeral dev/test stores). Valid values: "ENABLED", "DISABLED".
EOT
 type = string
 default = "ENABLED"

 validation {
 condition = contains(["ENABLED", "DISABLED"], var.deletion_protection)
 error_message = "deletion_protection must be one of: ENABLED, DISABLED."
 }
}

variable "schema_definition" {
 description = <<EOT
Cedar schema for the policy store, as a JSON-encoded string (build it with
jsonencode() so Terraform renders valid JSON and you avoid whitespace drift).
Defines the entity types and actions that STRICT-mode validation checks every
policy and policy template against. Null (default) creates the store with no
schema attached — only valid when validation_mode = "OFF"; a variable
validation below hard-fails plan if you leave this null while validation_mode
is "STRICT". Wire the caller's Cedar schema JSON in directly, e.g.:
 schema_definition = jsonencode({
 MyApp = {
 entityTypes = { User = {}, Document = {} }
 actions = { view = {}, edit = {} }
 }
 })
EOT
 type = string
 default = null

 validation {
 condition = var.schema_definition == null || can(jsondecode(var.schema_definition))
 error_message = "schema_definition must be null or a valid JSON-encoded Cedar schema string (use jsonencode())."
 }

 validation {
 condition = var.validation_mode != "STRICT" || var.schema_definition != null
 error_message = "validation_mode = STRICT requires schema_definition to be set — Verified Permissions validates every policy/template against the schema in STRICT mode, so a schema-less STRICT store either rejects all typed policies or silently skips validation."
 }
}

###############################################################################
# Policy templates
###############################################################################

variable "policy_templates" {
 description = <<EOT
Map of Cedar policy templates keyed by a caller-supplied stable name. Each
template is one aws_verifiedpermissions_policy_template, referenced from
policies[*].template_linked.policy_template_key by this same map key.
 statement = (Required) Cedar policy template text, using ?principal /
 ?resource placeholders, e.g.:
 "permit (principal in ?principal, action in
 PhotoFlash::Action::\"FullPhotoAccess\", resource == ?resource)
 unless { resource.IsPrivate };"
 description = (Optional) Human-readable description of the template's intent.
EOT
 type = map(object({
 statement = string
 description = optional(string)
 }))
 default = {}
}

###############################################################################
# Policies
###############################################################################

variable "policies" {
 description = <<EOT
Map of Cedar policies keyed by a caller-supplied stable name. Each policy is one
aws_verifiedpermissions_policy — either a static policy (a complete, standalone
Cedar statement) or a template-linked policy (a reference to an entry in
policy_templates with concrete principal/resource entities substituted for the
template's ?principal/?resource placeholders). Set exactly one of static or
template_linked per entry — a variable validation below enforces this.
 static = (Optional, exactly one of static/template_linked required)
 statement = (Required) Complete Cedar policy statement text, e.g.
 "permit (principal, action == Action::\"view\", resource in
 Album::\"test_album\");"
 description = (Optional) Human-readable description of this static policy.
 template_linked = (Optional, exactly one of static/template_linked required)
 policy_template_key = (Required) Key into var.policy_templates identifying
 which template this policy links to.
 principal = (Optional) Concrete principal entity substituted for the
 template's ?principal placeholder.
 entity_id = (Required) Entity ID of the principal (e.g. a Cognito sub
 or application user ID).
 entity_type = (Required) Cedar entity type of the principal (e.g.
 "MyCorp::User"), matching a type declared in schema_definition.
 resource = (Optional) Concrete resource entity substituted for the
 template's ?resource placeholder.
 entity_id = (Required) Entity ID of the resource.
 entity_type = (Required) Cedar entity type of the resource, matching a
 type declared in schema_definition.
EOT
 type = map(object({
 static = optional(object({
 statement = string
 description = optional(string)
 }))
 template_linked = optional(object({
 policy_template_key = string
 principal = optional(object({
 entity_id = string
 entity_type = string
 }))
 resource = optional(object({
 entity_id = string
 entity_type = string
 }))
 }))
 }))
 default = {}

 validation {
 condition = alltrue([for k, v in var.policies: (v.static != null) != (v.template_linked != null)])
 error_message = "Each entry in policies must set exactly one of static or template_linked, never both and never neither."
 }
}

###############################################################################
# Identity sources
###############################################################################

variable "identity_sources" {
 description = <<EOT
Map of identity sources keyed by a caller-supplied stable name. Each identity
source is one aws_verifiedpermissions_identity_source, mapping authenticated
tokens from a Cognito user pool or an external OIDC IdP into Cedar principal
entities. Set exactly one of configuration.cognito_user_pool or
configuration.openid_connect per entry — a variable validation below enforces
this. Within configuration.openid_connect.token_selection, set exactly one of
access_token_only or identity_token_only — likewise enforced below.
 principal_entity_type = (Optional) Cedar entity type/namespace assigned to
 principals authenticated by this source (e.g. "MyCorp::User"). Left null,
 AWS computes a default.
 configuration.cognito_user_pool = (Optional, exactly one of
 cognito_user_pool/openid_connect required)
 user_pool_arn = (Required) ARN of the Cognito user pool holding the
 identities to authorize. Wire from terraform-aws-cognito.
 client_ids = (Optional) App client IDs (from terraform-aws-cognito) whose
 tokens this identity source accepts. Null accepts all
 clients on the pool.
 group_configuration = (Optional) Maps Cognito user-pool groups to a Cedar
 group entity type.
 group_entity_type = (Optional) Cedar entity type mapped to the user
 pool's groups. Provider default: "AWS::CognitoGroup".
 configuration.openid_connect = (Optional, exactly one of
 cognito_user_pool/openid_connect required)
 issuer = (Required) Issuer URL of the external OIDC IdP; must
 serve an OIDC discovery document at
 <issuer>/.well-known/openid-configuration.
 entity_id_prefix = (Optional) String prefixed to principal entity IDs
 derived from this IdP's tokens.
 token_selection = (Required) Which OIDC token type this source processes.
 Set exactly one of the two nested objects.
 access_token_only = (Optional)
 audiences = (Optional) Accepted `aud` claim values.
 principal_id_claim = (Optional) Claim used as the principal ID.
 identity_token_only = (Optional)
 client_ids = (Optional) Accepted ID-token audience/client-id
 claim values.
 principal_id_claim = (Optional) Claim used as the principal ID.
 group_configuration = (Optional) Maps an OIDC group claim to a Cedar group
 entity type. Both fields are required together when this block is set.
 group_claim = (Required) Token claim interpreted as group
 membership (e.g. "groups").
 group_entity_type = (Required) Cedar entity type mapped to the claim's
 groups (e.g. "MyCorp::UserGroup").
EOT
 type = map(object({
 principal_entity_type = optional(string)
 configuration = object({
 cognito_user_pool = optional(object({
 user_pool_arn = string
 client_ids = optional(list(string))
 group_configuration = optional(object({
 group_entity_type = optional(string)
 }))
 }))
 openid_connect = optional(object({
 issuer = string
 entity_id_prefix = optional(string)
 token_selection = object({
 access_token_only = optional(object({
 audiences = optional(list(string))
 principal_id_claim = optional(string)
 }))
 identity_token_only = optional(object({
 client_ids = optional(list(string))
 principal_id_claim = optional(string)
 }))
 })
 group_configuration = optional(object({
 group_claim = string
 group_entity_type = string
 }))
 }))
 })
 }))
 default = {}

 validation {
 condition = alltrue([
 for k, v in var.identity_sources:
 (v.configuration.cognito_user_pool != null) != (v.configuration.openid_connect != null)
 ])
 error_message = "Each entry in identity_sources.configuration must set exactly one of cognito_user_pool or openid_connect, never both and never neither."
 }

 validation {
 condition = alltrue([
 for k, v in var.identity_sources:
 v.configuration.openid_connect == null || ((v.configuration.openid_connect.token_selection.access_token_only != null) !=
 (v.configuration.openid_connect.token_selection.identity_token_only != null))
 ])
 error_message = "Each identity_sources entry using configuration.openid_connect must set exactly one of token_selection.access_token_only or token_selection.identity_token_only, never both and never neither."
 }
}

###############################################################################
# Universal tail
#
# tags applies ONLY to aws_verifiedpermissions_policy_store — it is the sole
# resource in this family with a tags argument. policy/policy_template/schema/
# identity_source have no tags argument in the v6.54.0 schema (confirmed via
# `terraform providers schema -json`); do not expect tags to propagate there.
#
# No timeouts variable: none of the five resources in this family declare a
# customizable timeouts block in the schema, matching the precedent already
# set by terraform-aws-iam-policy (whose aws_iam_policy resource likewise has none).
###############################################################################

variable "tags" {
 description = <<EOT
A map of tags to assign to the policy store. These merge with provider-level
default_tags; resource tags win on key conflict. The computed tags_all output
reflects the merged set. NOTE: only aws_verifiedpermissions_policy_store
supports tags in this resource family — policies, policy templates, the
schema, and identity sources have no tags argument.
EOT
 type = map(string)
 default = {}
}
