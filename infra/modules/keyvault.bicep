param sfx string
param location string

resource kv 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: 'kv-poc-${sfx}'
  location: location
  properties: {
    tenantId: subscription().tenantId
    sku: {
      family: 'A'
      name: 'standard'
    }
    enableRbacAuthorization: true
    enableSoftDelete: true
    networkAcls: {
      defaultAction: 'Allow'
      bypass: 'AzureServices'
    }
  }
}

output name string = kv.name
output id string = kv.id
output vaultUri string = kv.properties.vaultUri
