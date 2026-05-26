targetScope = 'resourceGroup'

param location string
param appName string
param environment string
param resourceName string = ''
param tags object

param enableDiagLogging bool
param logAnalyticsId string

param enablePrivateNetworking bool

var resolvedSpeechServiceName = empty(resourceName) ? toLower('${appName}-${environment}-speech') : toLower(resourceName)

// Import diagnostic settings configurations
module diagnosticConfigs 'diagnosticSettings.bicep' = if (enableDiagLogging) {
  name: 'diagnosticConfigs'
}

// deploy speech service if required
resource speechService 'Microsoft.CognitiveServices/accounts@2024-10-01' = {
  name: resolvedSpeechServiceName
  location: location
  kind: 'SpeechServices'
  sku: {
    name: 'S0'
  }
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    publicNetworkAccess: enablePrivateNetworking ? 'Disabled' : 'Enabled'
    customSubDomainName: resolvedSpeechServiceName
  }
  tags: tags
}

// configure diagnostic settings for speech service
resource speechServiceDiagnostics 'Microsoft.Insights/diagnosticSettings@2021-05-01-preview' = if (enableDiagLogging) {
  name: toLower('${speechService.name}-diagnostics')
  scope: speechService
  properties: {
    workspaceId: logAnalyticsId
    #disable-next-line BCP318 // expect one value to be null
    logs: diagnosticConfigs.outputs.standardLogCategories
    #disable-next-line BCP318 // expect one value to be null
    metrics: diagnosticConfigs.outputs.standardMetricsCategories
  }
}

output speechServiceName string = speechService.name
output speechServiceEndpoint string = speechService.properties.endpoint
