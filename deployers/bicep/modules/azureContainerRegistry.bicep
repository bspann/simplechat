targetScope = 'resourceGroup'

param location string
param acrName string
param tags object

param enableDiagLogging bool
param logAnalyticsId string

param authenticationType string = 'key'
param enablePrivateNetworking bool
param enforceNoPublicNetworkAccess bool = false
param allowedIpAddresses array = []

// Import diagnostic settings configurations
module diagnosticConfigs 'diagnosticSettings.bicep' = if (enableDiagLogging) {
  name: 'diagnosticConfigs'
}

// azure container registry
resource acr 'Microsoft.ContainerRegistry/registries@2025-04-01' = {
  name: acrName
  location: location

  sku: {
    name: enablePrivateNetworking ? 'Premium' : 'Standard'
  }
  properties: {
    adminUserEnabled: (authenticationType == 'managed_identity' || enforceNoPublicNetworkAccess) ? false : true
    publicNetworkAccess: (enablePrivateNetworking || enforceNoPublicNetworkAccess) ? 'Disabled' : 'Enabled'
    networkRuleBypassOptions: enablePrivateNetworking ? 'AzureServices' : 'None'
    networkRuleSet: enablePrivateNetworking ? {
      defaultAction: 'Allow'
      ipRules: allowedIpAddresses
    } : null
  }
  tags: tags
}

// configure diagnostic settings for azure container registry
resource acrDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (enableDiagLogging) {
  name: toLower('${acr.name}-diagnostics')
  scope: acr
  properties: {
    workspaceId: logAnalyticsId
    #disable-next-line BCP318 // expect one value to be null
    logs: diagnosticConfigs.outputs.standardLogCategories
    #disable-next-line BCP318 // expect one value to be null
    metrics: diagnosticConfigs.outputs.standardMetricsCategories
  }
}

output acrName string = acr.name
output acrResourceGroup string = resourceGroup().name
