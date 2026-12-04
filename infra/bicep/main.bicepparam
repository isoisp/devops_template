// Example parameters for infra/bicep/main.bicep.
// Placeholders only. Do not put secrets, connection strings, or subscription IDs here.
using 'main.bicep'

param environmentName = 'dev'
param workloadName = 'agenticapi'
param containerImage = 'example.azurecr.io/order-agentic-api:placeholder'

// Omit location to use the resource group region.
// Omit zoneRedundant, minReplicas, maxReplicas, and tags to use template defaults.
// Prod: zone redundant, min 2, max 15, log retention 60.
// Non-prod: min 0, max 3, log retention 30.
// This example is dev, so zone redundancy stays off and infrastructureSubnetId can be omitted.
// For prod, set infrastructureSubnetId to an existing subnet delegated to Microsoft.App/environments.
