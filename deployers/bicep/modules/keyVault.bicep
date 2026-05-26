targetScope = 'resourceGroup'

param location string
param appName string
param environment string
param resourceName string = ''
param tags object

param enableDiagLogging bool
param logAnalyticsId string

param enablePrivateNetworking bool = false
param enforceNoPublicNetworkAccess bool = false

var resolvedKeyVaultName = empty(resourceName) ? toLower('${appName}-${environment}-kv') : toLower(resourceName)

// Import diagnostic settings configurations
module diagnosticConfigs 'diagnosticSettings.bicep' = if (enableDiagLogging) {
  name: 'diagnosticConfigs'
}

// key vault resource 
resource kv 'Microsoft.KeyVault/vaults@2024-11-01' = {
  name: resolvedKeyVaultName
  location: location
  properties: {
    tenantId: subscription().tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    accessPolicies: []
    enabledForDeployment: false
    enabledForDiskEncryption: false
    enabledForTemplateDeployment: false
    publicNetworkAccess: (enablePrivateNetworking || enforceNoPublicNetworkAccess) ? 'Disabled' : 'Enabled'
    enableRbacAuthorization: true
  }
  tags: tags
}

// configure diagnostic settings for key vault
resource kvDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (enableDiagLogging) {
  name: toLower('${kv.name}-diagnostics')
  scope: kv
  properties: {
    workspaceId: logAnalyticsId
    #disable-next-line BCP318 // expect one value to be null
    logs: diagnosticConfigs.outputs.standardLogCategories
    #disable-next-line BCP318 // expect one value to be null
    metrics: diagnosticConfigs.outputs.standardMetricsCategories
  }
}

output keyVaultId string = kv.id
output keyVaultName string = kv.name
output keyVaultUri string = kv.properties.vaultUri
