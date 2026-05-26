# SimpleChat Azure Government Novice Deployment Guide (v0.241.009)

Implemented in version: **0.241.009**
Related hardening runbook: `IL5_PRIVATE_NETWORKING_HARDENING_RUNBOOK.md`

## Who This Guide Is For

This guide is for first-time Azure users who need to deploy their own cloned copy of SimpleChat into an Azure Government subscription.

If you already understand AZD, Bicep, and private networking, use the IL5 hardening runbook directly. Otherwise, follow this guide end-to-end.

## What You Will Deploy

- Resource group for SimpleChat
- App Service and container image deployment flow
- Azure OpenAI integration
- Optional IL5/private networking posture controls

## Prerequisites

1. Azure Government subscription where you have at least Contributor.
2. Git installed.
3. Azure CLI installed.
4. Azure Developer CLI (azd) installed.
5. Docker installed (for local image build/push if needed by your flow).

## Step 1: Clone the Repository

```bash
git clone https://github.com/Azure/generative-ai-with-javascript.git simplechat-clone
cd simplechat-clone
```

If you already have this repo cloned, go to your existing local path.

## Step 2: Authenticate to Azure Government

```bash
az cloud set --name AzureUSGovernment
az login
az account show --output table
```

If you have multiple subscriptions:

```bash
az account set --subscription "<YOUR_SUBSCRIPTION_NAME_OR_ID>"
```

## Step 3: Initialize an AZD Environment

From the repository root:

```bash
azd env new
```

Use a short environment name such as `govdemo` when prompted.

## Step 4: Set Required Environment Values

Set values into your AZD environment using `azd env set`.

```bash
azd env set AZURE_LOCATION usgovvirginia
azd env set AUTHENTICATION_TYPE managed_identity
azd env set ENABLE_DIAG_LOGGING true
azd env set ENABLE_PRIVATE_NETWORKING true
azd env set ENABLE_IL5_PROFILE true
azd env set FORCE_DISABLE_PUBLIC_NETWORK_ACCESS true
azd env set DEPLOY_REDIS_CACHE false
```

If reusing an existing VNet, set these too:

```bash
azd env set EXISTING_VNET_RESOURCE_ID "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>"
azd env set EXISTING_APP_SERVICE_SUBNET_RESOURCE_ID "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<appsvc-subnet>"
azd env set EXISTING_PRIVATE_ENDPOINT_SUBNET_RESOURCE_ID "/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/virtualNetworks/<vnet>/subnets/<pe-subnet>"
```

Optional private DNS zone config JSON:

```bash
azd env set PRIVATE_DNS_ZONE_CONFIGS '{"keyVault":{"zoneResourceId":"/subscriptions/<sub>/resourceGroups/<rg>/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.usgovcloudapi.net","createVNetLink":true}}'
```

## Step 5: Validate Template Compilation

```bash
cd deployers/bicep
az bicep build --file main.bicep
cd ..
```

Expected: no build errors.

## Step 6: Run Safe Preview First

```bash
azd provision --preview --no-prompt || azd provision --preview
```

Expected:

- Preview completes.
- No model deprecation or quota-blocking validation errors.

If preview fails on model capacity/version, use the defaults already wired in `deployers/bicep/main.bicep` for Azure Government.

## Step 7: Provision and Deploy

```bash
azd provision
azd deploy
```

If your workflow uses a combined command:

```bash
azd up
```

## Step 8: Verify Key IL5 Outcomes

1. Managed identity mode is in effect (`AUTHENTICATION_TYPE=managed_identity`).
2. Diagnostics are enabled.
3. Redis is not deployed in IL5 profile mode.
4. Public network access hardening logic is in IaC for Key Vault, Cosmos DB, ACR, and App Service.

## Step 9: Validate Without Changing Production Settings

To create documentation evidence without applying changes:

1. Open Key Vault Networking page in Azure Portal.
2. Select `Disable public access`.
3. Do not click Apply.
4. Capture screenshot.
5. Click `Discard changes`.

This is the pattern used for the portal evidence image in this versioned documentation.

## Common Issues and Fixes

1. Wrong cloud selected:
- Run `az cloud set --name AzureUSGovernment` and re-login.

2. Permission errors creating role assignments:
- Confirm you have Owner or User Access Administrator where role assignments are needed.

3. Existing VNet mode fails prereqs:
- Ensure both existing subnet IDs are set.
- Ensure private DNS links are valid for reused zones.

4. Preview fails on OpenAI model combo:
- Keep Azure Government defaults from `deployers/bicep/main.bicep`.
- Avoid forcing custom incompatible model arrays.

## File References

- `deployers/bicep/main.bicep`
- `deployers/bicep/main.parameters.json`
- `deployers/bicep/validate_azd_prerequisites.py`
- `deployers/azure.yaml`
- `docs/explanation/features/v0.241.009/IL5_PRIVATE_NETWORKING_HARDENING_RUNBOOK.md`

## Next Step

After this novice deployment succeeds, use the IL5 hardening runbook for deeper controls and evidence collection.