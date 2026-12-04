output "appFqdn" {
  description = "Container App ingress FQDN. Same meaning as the Bicep output appFqdn."
  value       = azurerm_container_app.app.ingress[0].fqdn
}

output "appInsightsName" {
  description = "Application Insights component name. Same meaning as the Bicep output appInsightsName."
  value       = azurerm_application_insights.app.name
}
