targetScope = 'subscription'

metadata name = 'Advanced routing'
metadata description = 'This instance deploys a Standard_v2 gateway with an advanced routing rule.'

@description('Optional. The name of the resource group to deploy for testing purposes.')
@maxLength(90)
param resourceGroupName string = 'dep-${namePrefix}-network.applicationgateway-${serviceShort}-rg'

@description('Optional. The location to deploy resources to.')
param resourceLocation string = deployment().location

@description('Optional. A short identifier for the kind of deployment.')
param serviceShort string = 'nagadv'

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

resource publicIP 'Microsoft.Network/publicIPAddresses@2026-05-01' existing = {
  name: 'dep-${namePrefix}-pip-${serviceShort}'
  scope: resourceGroup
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
      disableDefaultServerHeaderInResponse: true
      backendAddressPools: [
        {
          name: 'unusedBackend'
        }
      ]
      backendHttpSettingsCollection: [
        {
          name: 'unusedBackendHttp'
          properties: {
            cookieBasedAffinity: 'Disabled'
            port: 80
            protocol: 'Http'
          }
        }
      ]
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
      redirectConfigurations: [
        {
          name: 'matched'
          properties: {
            redirectType: 'Found'
            targetUrl: 'https://contoso.com/matched'
          }
        }
        {
          name: 'fallback'
          properties: {
            redirectType: 'Found'
            targetUrl: 'https://contoso.com/fallback'
          }
        }
      ]
      advancedRoutingConditionSets: [
        {
          name: 'versionHeader'
          properties: {
            routingConditions: [
              {
                conditionType: 'Header'
                propertyName: 'X-App-Version'
                propertyValues: [
                  'v2'
                ]
              }
            ]
          }
        }
      ]
      advancedRoutingMaps: [
        {
          name: 'versionRouting'
          properties: {
            defaultRedirectConfiguration: {
              id: '${gatewayId}/redirectConfigurations/fallback'
            }
            advancedRoutingRules: [
              {
                name: 'version2'
                properties: {
                  priority: 100
                  advancedRoutingConditionSet: {
                    id: '${gatewayId}/advancedRoutingConditionSets/versionHeader'
                  }
                  redirectConfiguration: {
                    id: '${gatewayId}/redirectConfigurations/matched'
                  }
                }
              }
            ]
          }
        }
      ]
      requestRoutingRules: [
        {
          name: 'advanced'
          properties: {
            ruleType: 'AdvancedRouting'
            priority: 100
            httpListener: {
              id: '${gatewayId}/httpListeners/http'
            }
            advancedRoutingMap: {
              id: '${gatewayId}/advancedRoutingMaps/versionRouting'
            }
          }
        }
      ]
    }
  }
]

@description('The public IP address used to test the matching and fallback redirects.')
output publicIPAddress string = publicIP.properties.ipAddress
