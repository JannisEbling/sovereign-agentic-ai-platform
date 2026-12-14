output "resource_group_name" {
  value = azurerm_resource_group.this.name
}

output "foundry_project_id" {
  value = module.foundry_core.project_id
}

output "key_vault_id" {
  value = module.security_governance.key_vault_id
}

output "gateway_url" {
  value = var.enable_apim_gateway ? module.ai_gateway[0].gateway_url : null
}
