targetScope = 'subscription'

metadata name = 'Confidential Compute'
metadata description = 'This instance deploys a Standard_v2 gateway with Confidential Compute (preview). Requires a supported region.'

@description('Optional. The name of the resource group to deploy for testing purposes.')
@maxLength(90)
param resourceGroupName string = 'dep-${namePrefix}-network.applicationgateway-${serviceShort}-rg'

@description('Optional. A supported Confidential Compute region. See https://learn.microsoft.com/en-us/azure/application-gateway/confidential-compute-overview.')
param resourceLocation string = deployment().location

@description('Optional. A short identifier for the kind of deployment.')
param serviceShort string = 'nagcc'

@description('Optional. A token to inject into the name of each resource.')
param namePrefix string = '#_namePrefix_#'

resource resourceGroup 'Microsoft.Resources/resourceGroups@2025-04-01' = {
  name: resourceGroupName
  location: resourceLocation
}

module nestedDependencies '../basic/dependencies.bicep' = {
  scope: resourceGroup
  name: '${uniqueString(deployment().name, resourceLocation)}-nestedDependencies'
  params: {
    publicIPName: 'dep-${namePrefix}-pip-${serviceShort}'
    virtualNetworkName: 'dep-${namePrefix}-vnet-${serviceShort}'
    location: resourceLocation
  }
}

var resourceName = '${namePrefix}${serviceShort}001'
var gatewayId = '${resourceGroup.id}/providers/Microsoft.Network/applicationGateways/${resourceName}'

@batchSize(1)
module testDeployment '../../../main.bicep' = [
  for iteration in ['init', 'idem']: {
    scope: resourceGroup
    name: '${uniqueString(deployment().name, resourceLocation)}-test-${serviceShort}-${iteration}'
    params: {
      name: resourceName
      location: resourceLocation
      sku: 'Standard_v2'
      autoscaleMinCapacity: 0
      autoscaleMaxCapacity: 2
      deploymentTier: 'Standard'
      enableConfidentialCompute: true
      gatewayIPConfigurations: [
        {
          name: 'gatewayIp'
          properties: {
            subnet: {
              id: nestedDependencies.outputs.defaultSubnetResourceId
            }
          }
        }
      ]
      frontendIPConfigurations: [
        {
          name: 'frontendIp'
          properties: {
            publicIPAddress: {
              id: nestedDependencies.outputs.publicIPResourceId
            }
          }
        }
      ]
      frontendPorts: [
        {
          name: 'http'
          properties: {
            port: 80
          }
        }
      ]
      backendAddressPools: [
        {
          name: 'backend'
        }
      ]
      backendHttpSettingsCollection: [
        {
          name: 'backendHttp'
          properties: {
            port: 80
            protocol: 'Http'
            cookieBasedAffinity: 'Disabled'
          }
        }
      ]
      httpListeners: [
        {
          name: 'http'
          properties: {
            protocol: 'Http'
            frontendIPConfiguration: {
              id: '${gatewayId}/frontendIPConfigurations/frontendIp'
            }
            frontendPort: {
              id: '${gatewayId}/frontendPorts/http'
            }
          }
        }
      ]
      requestRoutingRules: [
        {
          name: 'http'
          properties: {
            ruleType: 'Basic'
            priority: 100
            httpListener: {
              id: '${gatewayId}/httpListeners/http'
            }
            backendAddressPool: {
              id: '${gatewayId}/backendAddressPools/backend'
            }
            backendHttpSettings: {
              id: '${gatewayId}/backendHttpSettingsCollection/backendHttp'
            }
          }
        }
      ]
    }
  }
]
