# IL5 Private Networking Hardening Runbook (v0.241.012)

Implemented in version: **0.241.012**
Related config update: `application/single_app/config.py` VERSION = `0.241.012`

## Overview and Purpose

This runbook explains, step by step, how a customer can apply IL5-aligned private networking hardening to the SimpleChat Azure deployment templates.

The goal is to move security posture enforcement into Infrastructure as Code (IaC), reduce post-deployment mutable security changes, and make `azd provision --preview` reliable in Azure Government environments.

Dependencies:

- Azure CLI and AZD installed and authenticated
- Azure subscription permissions for deployment and role assignments
- Existing VNet/subnets ready if using existing-VNet mode
- Private DNS zones available or creatable for private endpoint workloads

## Technical Specifications

### Architecture Overview

The hardening profile introduces these controls:

- IL5 profile flag in Bicep for policy-driven defaults
- No-public-network enforcement for key services (Key Vault, Cosmos DB, ACR, App Service)
- Managed identity preference in IL5 mode
- Diagnostics forced on in IL5 mode
- Existing VNet and private DNS link validation before provisioning
- Reduced post-provision mutation in `azure.yaml` hooks
- Azure Government OpenAI model defaults adjusted to avoid deprecation and quota failures

### Configuration Options

Primary environment parameters:

- `ENABLE_PRIVATE_NETWORKING`
- `ENABLE_IL5_PROFILE`
- `FORCE_DISABLE_PUBLIC_NETWORK_ACCESS`
- `AUTHENTICATION_TYPE`
- `ENABLE_DIAG_LOGGING`
- `DEPLOY_REDIS_CACHE`
- `EXISTING_VNET_RESOURCE_ID`
- `EXISTING_APP_SERVICE_SUBNET_RESOURCE_ID`
- `EXISTING_PRIVATE_ENDPOINT_SUBNET_RESOURCE_ID`
- `PRIVATE_DNS_ZONE_CONFIGS`

### File Structure

Files updated by this runbook:

- `deployers/bicep/main.bicep`
- `deployers/bicep/main.parameters.json`
- `deployers/bicep/modules/keyVault.bicep`
- `deployers/bicep/modules/cosmosDb.bicep`
- `deployers/bicep/modules/appService.bicep`
- `deployers/bicep/modules/azureContainerRegistry.bicep`
- `deployers/bicep/validate_azd_prerequisites.py`
- `deployers/azure.yaml`

## Usage Instructions

### Exact Change Set (Copy/Paste)

This section captures every required change with concrete before/after snippets.

### 1) Core orchestration and policy flags

File: `deployers/bicep/main.bicep`

Add or confirm these effective IL5 and networking variables:

```bicep
var resolvedAuthenticationType = enableIl5Profile ? 'managed_identity' : authenticationType
var resolvedEnableDiagLogging = enableIl5Profile ? true : enableDiagLogging
var resolvedDeployRedisCache = enableIl5Profile ? false : deployRedisCache
var enforceNoPublicNetworkAccess = enableIl5Profile || forceDisablePublicNetworkAccess
```

Add or confirm Azure Government-safe OpenAI defaults:

```bicep
var resolvedOpenAIDeploymentType = isUsGovernmentCloud ? 'Standard' : openAIDeploymentType
var defaultGptModels = [
	{
		modelName: 'gpt-4o'
		modelVersion: '2024-11-20'
		skuName: resolvedOpenAIDeploymentType
		skuCapacity: isUsGovernmentCloud ? 20 : 100
	}
]
var resolvedGptModels = isUsGovernmentCloud ? defaultGptModels : (empty(gptModels) ? defaultGptModels : gptModels)
var resolvedEmbeddingModels = isUsGovernmentCloud ? defaultEmbeddingModels : (empty(embeddingModels) ? defaultEmbeddingModels : embeddingModels)
```

### 2) Private endpoint subnet policy fix (required for PE creation)

File: `deployers/bicep/main.bicep`

Replace this block:

```bicep
{
	name: 'PrivateEndpoints'
	addressPrefix: '10.0.2.0/24'
	enablePrivateEndpointNetworkPolicies: true
	enablePrivateLinkServiceNetworkPolicies: true
}
```

With:

```bicep
{
	name: 'PrivateEndpoints'
	addressPrefix: '10.0.2.0/24'
	enablePrivateEndpointNetworkPolicies: false
	enablePrivateLinkServiceNetworkPolicies: true
}
```

### 3) Diagnostic category group fix (required to avoid BadRequest)

File: `deployers/bicep/modules/diagnosticSettings.bicep`

Replace this block:

```bicep
var standardLogCategories = [
	{
		categoryGroup: 'Audit'
		enabled: true
		retentionPolicy: standardRetentionPolicy
	}
	{
		categoryGroup: 'allLogs'
		enabled: true
		retentionPolicy: standardRetentionPolicy
	}
]
```

With:

```bicep
var standardLogCategories = [
	{
		categoryGroup: 'allLogs'
		enabled: true
		retentionPolicy: standardRetentionPolicy
	}
]
```

### 4) No-public enforcement in service modules

File: `deployers/bicep/modules/keyVault.bicep`

```bicep
param enforceNoPublicNetworkAccess bool = false
...
publicNetworkAccess: (enablePrivateNetworking || enforceNoPublicNetworkAccess) ? 'Disabled' : 'Enabled'
```

File: `deployers/bicep/modules/cosmosDb.bicep`

```bicep
param enforceNoPublicNetworkAccess bool = false
...
publicNetworkAccess: (enablePrivateNetworking || enforceNoPublicNetworkAccess) ? 'Disabled' : 'Enabled'
```

File: `deployers/bicep/modules/appService.bicep`

```bicep
param enforceNoPublicNetworkAccess bool = false
...
publicNetworkAccess: (enablePrivateNetworking || enforceNoPublicNetworkAccess) ? 'Disabled' : 'Enabled'
```

File: `deployers/bicep/modules/azureContainerRegistry.bicep`

```bicep
param authenticationType string = 'key'
param enforceNoPublicNetworkAccess bool = false
...
adminUserEnabled: (authenticationType == 'managed_identity' || enforceNoPublicNetworkAccess) ? false : true
publicNetworkAccess: (enablePrivateNetworking || enforceNoPublicNetworkAccess) ? 'Disabled' : 'Enabled'
```

### 5) Existing VNet and DNS link enforcement

File: `deployers/bicep/validate_azd_prerequisites.py`

Confirm IL5 validation logic includes these checks:

```python
if enable_il5_profile:
		if authentication_type != 'managed_identity':
				...
		if not enable_diag_logging:
				...
		if deploy_redis_cache:
				...
		if not enable_private_networking and not force_disable_public_network_access:
				...
```

Confirm subnet pairing enforcement for inference mode:

```python
elif app_subnet_id or pe_subnet_id:
		...
		if not app_subnet_id:
				missing.append('AZURE_ENV_EXISTING_APP_SERVICE_SUBNET_RESOURCE_ID')
		if not pe_subnet_id:
				missing.append('AZURE_ENV_EXISTING_PRIVATE_ENDPOINT_SUBNET_RESOURCE_ID')
```

Confirm IL5 DNS link enforcement:

```python
if enable_il5_profile and zone_resource_id and not create_vnet_link:
		print(
				f"ERROR: IL5 profile requires createVNetLink=true for reused DNS zone config '{zone_name}'.",
				file=sys.stderr,
		)
		return 1
```

### 6) Reduce post-provision security mutations

File: `deployers/azure.yaml`

In `postprovision` POSIX flow, ensure this conditional path exists:

```bash
if [ "${var_authenticationType}" = "key" ]; then
	export var_cosmosDb_key=$(az cosmosdb keys list ...)
	if [ "${var_enableIl5Profile}" = "true" ] || [ "${var_forceDisablePublicNetworkAccess}" = "true" ]; then
		echo "ℹ Skipping deployment-runner Cosmos firewall mutation for IL5/no-public profile"
	else
		... ensure_cosmos_runner_access ...
	fi
else
	echo "ℹ Skipping Cosmos key retrieval and firewall mutation for managed identity authentication"
fi
```

### 7) Parameter mappings for IL5 and custom naming

File: `deployers/bicep/main.parameters.json`

Confirm these mappings:

```json
"enableIl5Profile": {
	"value": "${ENABLE_IL5_PROFILE}"
},
"forceDisablePublicNetworkAccess": {
	"value": "${FORCE_DISABLE_PUBLIC_NETWORK_ACCESS}"
},
"systemName": {
	"value": "${SYSTEM_NAME}"
},
"regionShort": {
	"value": "${REGION_SHORT}"
},
"resourceGroupFunction": {
	"value": "${RESOURCE_GROUP_FUNCTION}"
},
"resourceGroupSequence": {
	"value": "${RESOURCE_GROUP_SEQUENCE}"
}
```

AZD preprovision validation also reads these environment variable names directly (with non-prefixed fallback names):

- AZURE_ENV_EXISTING_VNET_RESOURCE_ID (fallback: EXISTING_VNET_RESOURCE_ID)
- AZURE_ENV_EXISTING_APP_SERVICE_SUBNET_RESOURCE_ID (fallback: EXISTING_APP_SERVICE_SUBNET_RESOURCE_ID)
- AZURE_ENV_EXISTING_PRIVATE_ENDPOINT_SUBNET_RESOURCE_ID (fallback: EXISTING_PRIVATE_ENDPOINT_SUBNET_RESOURCE_ID)

If private networking is enabled and you want to reuse an existing VNet, set all three values before running provision.

Use these AZD commands to set them:

```bash
azd env set EXISTING_VNET_RESOURCE_ID "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>"
azd env set EXISTING_APP_SERVICE_SUBNET_RESOURCE_ID "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<appsvc-subnet>"
azd env set EXISTING_PRIVATE_ENDPOINT_SUBNET_RESOURCE_ID "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<private-endpoint-subnet>"
```

Optional fourth setting when reusing private DNS zones:

```bash
azd env set PRIVATE_DNS_ZONE_CONFIGS '{"keyVault":{"zoneResourceId":"/subscriptions/<sub>/resourceGroups/<dns-rg>/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net","createVNetLink":true},"cosmosDb":{"zoneResourceId":"/subscriptions/<sub>/resourceGroups/<dns-rg>/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com","createVNetLink":true}}'
```

### 8) Apply customer naming convention across resources

File: `deployers/bicep/main.bicep`

Add or confirm centralized naming variables:

```bicep
var useCustomRgNaming = !empty(systemName) && !empty(regionShort)
var namingBase = toLower('${systemName}-${environment}-${regionShort}')
var namingBaseCompact = toLower(replace('${systemName}${environment}${regionShort}', '-', ''))
var rgName = useCustomRgNaming
	? toLower('rg-${systemName}-${environment}-${regionShort}-${resourceGroupFunction}${resourceGroupSequence}')
	: '${appName}-${environment}-rg'
var acrName = useCustomRgNaming ? take('acr${namingBaseCompact}${resourceGroupSequence}', 50) : toLower('${appName}${environment}acr')
var vNetName = useCustomRgNaming ? toLower('vnet-${systemName}-${environment}-${regionShort}-net${resourceGroupSequence}') : '${appName}-${environment}-vnet'
var logAnalyticsName = useCustomRgNaming ? toLower('log-${namingBase}-la${resourceGroupSequence}') : ''
var applicationInsightsName = useCustomRgNaming ? toLower('appi-${namingBase}-ai${resourceGroupSequence}') : ''
var keyVaultName = useCustomRgNaming ? toLower('kv-${namingBase}-kv${resourceGroupSequence}') : ''
var cosmosDbName = useCustomRgNaming ? toLower('cosmos-${namingBase}-db${resourceGroupSequence}') : ''
var searchServiceName = useCustomRgNaming ? toLower('srch-${namingBase}-search${resourceGroupSequence}') : ''
var docIntelName = useCustomRgNaming ? toLower('doci-${namingBase}-doc${resourceGroupSequence}') : ''
var storageAccountName = useCustomRgNaming ? take('st${namingBaseCompact}${resourceGroupSequence}', 24) : toLower('${appName}${environment}sa')
var openAIName = useCustomRgNaming ? toLower('oai-${namingBase}-openai${resourceGroupSequence}') : ''
var appServicePlanName = useCustomRgNaming ? toLower('asp-${namingBase}-asp${resourceGroupSequence}') : ''
var appServiceName = useCustomRgNaming ? toLower('app-${namingBase}-app${resourceGroupSequence}') : ''
var contentSafetyName = useCustomRgNaming ? toLower('cs-${namingBase}-contentsafety${resourceGroupSequence}') : ''
var redisCacheName = useCustomRgNaming ? toLower('redis-${namingBase}-redis${resourceGroupSequence}') : ''
var speechServiceName = useCustomRgNaming ? toLower('speech-${namingBase}-speech${resourceGroupSequence}') : ''
var videoIndexerName = useCustomRgNaming ? toLower('video-${namingBase}-video${resourceGroupSequence}') : ''
```

Pass these names into modules via explicit params:

```bicep
resourceName: logAnalyticsName
resourceName: applicationInsightsName
resourceName: keyVaultName
resourceName: cosmosDbName
resourceName: searchServiceName
resourceName: docIntelName
storageAccountName: storageAccountName
resourceName: openAIName
resourceName: appServicePlanName
webAppName: appServiceName
resourceName: contentSafetyName
resourceName: redisCacheName
resourceName: speechServiceName
resourceName: videoIndexerName
```

And in private networking naming pass-through:

```bicep
appName: useCustomRgNaming ? systemName : appName
environment: useCustomRgNaming ? '${environment}-${regionShort}-${resourceGroupSequence}' : environment
```

And update output:

```bicep
output var_acrName string = acrName
```

### 9) Module-level naming override lines

Add this pattern to each module listed below:

```bicep
param resourceName string = ''
var resolvedXName = empty(resourceName) ? toLower('${appName}-${environment}-...') : toLower(resourceName)
resource ... {
	name: resolvedXName
}
```

Files requiring that pattern:

- `deployers/bicep/modules/logAnalyticsWorkspace.bicep`
- `deployers/bicep/modules/applicationInsights.bicep`
- `deployers/bicep/modules/keyVault.bicep`
- `deployers/bicep/modules/cosmosDb.bicep`
- `deployers/bicep/modules/search.bicep`
- `deployers/bicep/modules/documentIntelligence.bicep`
- `deployers/bicep/modules/openAI.bicep`
- `deployers/bicep/modules/appServicePlan.bicep`
- `deployers/bicep/modules/contentSafety.bicep`
- `deployers/bicep/modules/redisCache.bicep`
- `deployers/bicep/modules/speechService.bicep`
- `deployers/bicep/modules/videoIndexer.bicep`

Module-specific name params:

- `deployers/bicep/modules/appService.bicep`

```bicep
param webAppName string = ''
var resolvedWebAppName = empty(webAppName) ? toLower('${appName}-${environment}-app') : toLower(webAppName)
...
name: resolvedWebAppName
```

- `deployers/bicep/modules/storageAccount.bicep`

```bicep
param storageAccountName string = ''
var resolvedStorageAccountName = empty(storageAccountName) ? toLower('${appName}${environment}sa') : toLower(storageAccountName)
...
name: resolvedStorageAccountName
```

### 10) Validate deployment

Run from repository root:

```bash
cd deployers/bicep
az bicep build --file main.bicep

cd ..
azd provision --preview --no-prompt || azd provision --preview
```

Expected result:

- Bicep build succeeds.
- AZD preview succeeds without model deprecation/quota blocking errors.
- No `CategoryGroup: 'Audit' is not supported` error.
- No `PrivateEndpointCannotBeCreatedInSubnetThatHasNetworkPoliciesEnabled` error.

## Screenshot Guide

The following screenshots have been generated and embedded for customer-facing evidence.

1. AZD preview success evidence

![AZD preview success](../../../images/runbooks/il5_preview_success.png)

2. IL5 environment/parameter flag mapping evidence

![IL5 env flags](../../../images/runbooks/il5_env_flags.png)

3. Bicep no-public enforcement logic evidence

![No-public enforcement logic](../../../images/runbooks/il5_bicep_enforcement.png)

4. Azure Portal public access validation

![Portal validation](../../../images/runbooks/il5_portal_public_access_disabled.png)

Note: The portal image now shows a documentation-only staged change where "Disable public access" is selected and the Apply button is highlighted. The Apply button was not clicked, and changes were discarded after capture.

## Testing and Validation

### Test Coverage

Recommended checks:

1. `az bicep build --file deployers/bicep/main.bicep`
2. `azd provision --preview --no-prompt`
3. Validate no post-up mutation commands remain in `deployers/azure.yaml`
4. Confirm effective IL5 symbols are present in `deployers/bicep/main.bicep`

### Performance Considerations

- Enabling diagnostics on all services increases Log Analytics ingestion volume.
- Lowering model capacity reduces immediate quota pressure but may reduce throughput.

### Known Limitations

- Redis is intentionally disabled under IL5 profile until a private-endpoint-compliant Redis strategy is implemented.
- Existing private DNS zones must be linked correctly to the target VNet or service resolution will fail.
- Cloud model availability and quotas can still vary by subscription and region.
