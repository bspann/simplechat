targetScope = 'resourceGroup'

param location string
param appName string
param environment string
param resourceName string = ''
param tags object

var resolvedLogAnalyticsName = empty(resourceName) ? toLower('${appName}-${environment}-la') : toLower(resourceName)

// log analytics workspace 
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2022-10-01' = {
  name: resolvedLogAnalyticsName
  location: location
  properties: {
    sku: {
      name: 'PerGB2018'
    }
  }
  tags: tags
}

output logAnalyticsId string = logAnalytics.id
