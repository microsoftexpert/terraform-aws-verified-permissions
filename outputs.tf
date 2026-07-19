###############################################################################
# Primary outputs (id + arn) — policy store
###############################################################################

output "id" {
 description = "The ID of the policy store (e.g. DxQg2j8xvXJQ1tQCYNWj9T)."
 value = aws_verifiedpermissions_policy_store.this.id
}

output "arn" {
 description = <<EOT
The ARN of the policy store (cross-resource reference type). This is the only
resource in this family that exposes an ARN — policies, policy templates, the
schema, and identity sources do not.
EOT
 value = aws_verifiedpermissions_policy_store.this.arn
}

output "policy_store_id" {
 description = "Alias of id, named for direct use in sibling policy_store_id arguments on hand-authored aws_verifiedpermissions_* resources outside this module."
 value = aws_verifiedpermissions_policy_store.this.policy_store_id
}

output "deletion_protection" {
 description = "Whether the policy store currently has deletion protection enabled (ENABLED or DISABLED)."
 value = aws_verifiedpermissions_policy_store.this.deletion_protection
}

###############################################################################
# Schema
###############################################################################

output "schema_id" {
 description = "The ID of the attached Cedar schema, or null if schema_definition was not set."
 value = try(values(aws_verifiedpermissions_schema.this)[0].id, null)
}

output "schema_namespaces" {
 description = "Cedar namespaces declared by the attached schema, or null if schema_definition was not set."
 value = try(values(aws_verifiedpermissions_schema.this)[0].namespaces, null)
}

###############################################################################
# Policy templates
###############################################################################

output "policy_template_ids" {
 description = "Map of policy_templates key to the generated policy_template_id, for use in policies[*].template_linked.policy_template_key lookups elsewhere in the caller's configuration."
 value = { for k, v in aws_verifiedpermissions_policy_template.this: k => v.policy_template_id }
}

###############################################################################
# Policies
###############################################################################

output "policy_ids" {
 description = "Map of policies key to the generated policy_id."
 value = { for k, v in aws_verifiedpermissions_policy.this: k => v.policy_id }
}

###############################################################################
# Identity sources
###############################################################################

output "identity_source_ids" {
 description = <<EOT
Map of identity_sources key to the generated identity source id. NOTE: the
HashiCorp docs page for aws_verifiedpermissions_identity_source lists its
computed attribute as "policy_id" (a documentation copy-paste bug); the live
v6.54.0 schema exports only `id`, which is what this output reflects.
EOT
 value = { for k, v in aws_verifiedpermissions_identity_source.this: k => v.id }
}

###############################################################################
# Tags
#
# tags_all is emitted for the policy store only — it is the sole resource in
# this family with a tags argument.
###############################################################################

output "tags_all" {
 description = "All tags on the policy store, including those inherited from provider default_tags (resource tags win on key conflict)."
 value = aws_verifiedpermissions_policy_store.this.tags_all
}
