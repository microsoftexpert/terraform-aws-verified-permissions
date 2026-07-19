###############################################################################
# Policy store (keystone)
#
# The Cedar authorization container. No name/identifier argument exists on
# this resource — it is identified purely by the AWS-generated policy_store_id.
# Verified Permissions is regional (no us-east-1 coupling) and encrypts at rest
# with an AWS-owned key only (no customer-managed-KMS argument exists on any
# resource in this family).
###############################################################################

resource "aws_verifiedpermissions_policy_store" "this" {
 description = var.description

 deletion_protection = var.deletion_protection

 validation_settings {
 mode = var.validation_mode
 }

 tags = var.tags
}

###############################################################################
# Schema (singleton)
#
# Modeled as a toggled for_each (never count) to stay consistent with this
# library's "child collections use for_each" rule even for a true singleton:
# for_each yields exactly one instance keyed "this" when schema_definition is
# set, and zero instances otherwise.
###############################################################################

resource "aws_verifiedpermissions_schema" "this" {
 for_each = var.schema_definition != null ? { this = var.schema_definition }: {}

 policy_store_id = aws_verifiedpermissions_policy_store.this.policy_store_id

 definition {
 value = each.value
 }
}

###############################################################################
# Policy templates
#
# depends_on the schema so a first-apply with validation_mode = STRICT never
# races the schema write — templates/policies have no attribute-level
# reference to the schema resource, so Terraform has no implicit edge here.
###############################################################################

resource "aws_verifiedpermissions_policy_template" "this" {
 for_each = var.policy_templates

 policy_store_id = aws_verifiedpermissions_policy_store.this.policy_store_id
 statement = each.value.statement
 description = try(each.value.description, null)

 depends_on = [aws_verifiedpermissions_schema.this]
}

###############################################################################
# Policies (static or template-linked)
###############################################################################

resource "aws_verifiedpermissions_policy" "this" {
 for_each = var.policies

 policy_store_id = aws_verifiedpermissions_policy_store.this.policy_store_id

 definition {
 dynamic "static" {
 for_each = each.value.static != null ? [each.value.static]: []
 content {
 statement = static.value.statement
 description = try(static.value.description, null)
 }
 }

 dynamic "template_linked" {
 for_each = each.value.template_linked != null ? [each.value.template_linked]: []
 content {
 policy_template_id = try(aws_verifiedpermissions_policy_template.this[template_linked.value.policy_template_key].policy_template_id, null)

 dynamic "principal" {
 for_each = template_linked.value.principal != null ? [template_linked.value.principal]: []
 content {
 entity_id = principal.value.entity_id
 entity_type = principal.value.entity_type
 }
 }

 dynamic "resource" {
 for_each = template_linked.value.resource != null ? [template_linked.value.resource]: []
 content {
 entity_id = resource.value.entity_id
 entity_type = resource.value.entity_type
 }
 }
 }
 }
 }

 depends_on = [aws_verifiedpermissions_schema.this]
}

###############################################################################
# Identity sources (Cognito user pool or external OIDC)
###############################################################################

resource "aws_verifiedpermissions_identity_source" "this" {
 for_each = var.identity_sources

 policy_store_id = aws_verifiedpermissions_policy_store.this.policy_store_id
 principal_entity_type = try(each.value.principal_entity_type, null)

 configuration {
 dynamic "cognito_user_pool_configuration" {
 for_each = each.value.configuration.cognito_user_pool != null ? [each.value.configuration.cognito_user_pool]: []
 content {
 user_pool_arn = cognito_user_pool_configuration.value.user_pool_arn
 client_ids = try(cognito_user_pool_configuration.value.client_ids, null)

 dynamic "group_configuration" {
 for_each = try(cognito_user_pool_configuration.value.group_configuration, null) != null ? [cognito_user_pool_configuration.value.group_configuration]: []
 content {
 group_entity_type = try(group_configuration.value.group_entity_type, null)
 }
 }
 }
 }

 dynamic "open_id_connect_configuration" {
 for_each = each.value.configuration.openid_connect != null ? [each.value.configuration.openid_connect]: []
 content {
 issuer = open_id_connect_configuration.value.issuer
 entity_id_prefix = try(open_id_connect_configuration.value.entity_id_prefix, null)

 token_selection {
 dynamic "access_token_only" {
 for_each = open_id_connect_configuration.value.token_selection.access_token_only != null ? [open_id_connect_configuration.value.token_selection.access_token_only]: []
 content {
 audiences = try(access_token_only.value.audiences, null)
 principal_id_claim = try(access_token_only.value.principal_id_claim, null)
 }
 }

 dynamic "identity_token_only" {
 for_each = open_id_connect_configuration.value.token_selection.identity_token_only != null ? [open_id_connect_configuration.value.token_selection.identity_token_only]: []
 content {
 client_ids = try(identity_token_only.value.client_ids, null)
 principal_id_claim = try(identity_token_only.value.principal_id_claim, null)
 }
 }
 }

 dynamic "group_configuration" {
 for_each = try(open_id_connect_configuration.value.group_configuration, null) != null ? [open_id_connect_configuration.value.group_configuration]: []
 content {
 group_claim = group_configuration.value.group_claim
 group_entity_type = group_configuration.value.group_entity_type
 }
 }
 }
 }
 }

 depends_on = [aws_verifiedpermissions_schema.this]
}
