// =============================================================================
// AoYin Standardized Azure Container Apps + Observability + Security Bicep IP
// Covers Module A 3.1 (Repeatable IaC & Zone Redundancy) & Module B 1.1 / 3.1 / 4.1
// =============================================================================
targetScope = 'resourceGroup'

@description('Deployment environment (dev, staging, prod)')
@allowed(['dev', 'staging', 'prod'])
param environmentName string = 'prod'

@description('Workload short identifier')
param workloadName string = 'agenticapi'

@description('Azure region')
param location string = resourceGroup().location

@description('Enable multi-availability-zone redundancy for production resiliency')
param zoneRedundant bool = (environmentName == 'prod')

@description('Existing subnet resource ID. Required when zoneRedundant is true. Delegate the subnet to Microsoft.App/environments before deploy. This template does not create a virtual network.')
param infrastructureSubnetId string = ''

@description('Container image pushed by GitHub Actions')
param containerImage string

@description('Minimum container replicas')
param minReplicas int = (environmentName == 'prod' ? 2 : 0)

@description('Maximum container replicas')
param maxReplicas int = (environmentName == 'prod' ? 15 : 3)

@description('Mandatory FinOps & governance tags')
param tags object = {
  Environment: environmentName
  Workload: workloadName
  CostCenter: 'RnD-CloudNative'
  ManagedBy: 'Bicep-GitHubActions'
}

var suffix = uniqueString(resourceGroup().id, workloadName, environmentName)

// 1. User-Assigned Managed Identity (Zero static credentials for ACR & Key Vault)
resource uami 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-${workloadName}-${environmentName}-${suffix}'
  location: location
  tags: tags
}

// 2. Log Analytics Workspace + Application Insights (DevOps Feedback Loop M-B-3.1)
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2023-09-01' = {
  name: 'log-${workloadName}-${environmentName}-${suffix}'
  location: location
  tags: tags
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: environmentName == 'prod' ? 60 : 30
  }
}

resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: 'appi-${workloadName}-${environmentName}-${suffix}'
  location: location
  kind: 'web'
  tags: tags
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logAnalytics.id
  }
}

// 3. Azure Key Vault with RBAC & Purge Protection
resource keyVault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: take('kv${workloadName}${environmentName}${suffix}', 24)
  location: location
  tags: tags
  properties: {
    tenantId: subscription().tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 90
    enablePurgeProtection: true
  }
}

// 4. Managed Azure Container Apps Environment (Zone-Redundant in Prod)
resource acaEnv 'Microsoft.App/managedEnvironments@2024-03-01' = {
  name: 'cae-${workloadName}-${environmentName}'
  location: location
  tags: tags
  properties: zoneRedundant && empty(infrastructureSubnetId)
    ? fail('zoneRedundant requires infrastructureSubnetId. Pass an existing subnet delegated to Microsoft.App/environments.')
    : union({
        zoneRedundant: zoneRedundant
        appLogsConfiguration: {
          destination: 'log-analytics'
          logAnalyticsConfiguration: {
            customerId: logAnalytics.properties.customerId
            sharedKey: logAnalytics.listKeys().primarySharedKey
          }
        }
      }, empty(infrastructureSubnetId) ? {} : {
        vnetConfiguration: {
          infrastructureSubnetId: infrastructureSubnetId
        }
      })
}

// 5. Azure Container App with Health Probes & HTTP Auto-Scaling
resource containerApp 'Microsoft.App/containerApps@2024-03-01' = {
  name: 'ca-${workloadName}-${environmentName}'
  location: location
  tags: tags
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: {
      '${uami.id}': {}
    }
  }
  properties: {
    managedEnvironmentId: acaEnv.id
    configuration: {
      activeRevisionsMode: 'Multiple'
      ingress: {
        external: true
        targetPort: 8080
        transport: 'auto'
      }
    }
    template: {
      containers: [
        {
          name: workloadName
          image: containerImage
          resources: {
            cpu: json('1.0')
            memory: '2Gi'
          }
          env: [
            {
              name: 'APPLICATIONINSIGHTS_CONNECTION_STRING'
              value: appInsights.properties.ConnectionString
            }
            {
              name: 'AZURE_CLIENT_ID'
              value: uami.properties.clientId
            }
          ]
          probes: [
            {
              type: 'Liveness'
              httpGet: {
                path: '/healthz'
                port: 8080
              }
              periodSeconds: 15
            }
            {
              type: 'Readiness'
              httpGet: {
                path: '/readyz'
                port: 8080
              }
              periodSeconds: 10
            }
          ]
        }
      ]
      scale: {
        minReplicas: minReplicas
        maxReplicas: maxReplicas
        rules: [
          {
            name: 'http-concurrency-scale'
            http: {
              metadata: {
                concurrentRequests: '50'
              }
            }
          }
        ]
      }
    }
  }
}

output appFqdn string = containerApp.properties.configuration.ingress.fqdn
output appInsightsName string = appInsights.name
