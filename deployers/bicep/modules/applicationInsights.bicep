targetScope = 'resourceGroup'

param location string
param appName string
param environment string
param resourceName string = ''
param tags object

param logAnalyticsId string

var resolvedAppInsightsName = empty(resourceName) ? toLower('${appName}-${environment}-ai') : toLower(resourceName)

// application insights resource
resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: resolvedAppInsightsName
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logAnalyticsId
  }
  tags: tags
}

output appInsightsName string = appInsights.name
