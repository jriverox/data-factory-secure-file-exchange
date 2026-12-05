param sfx string
param location string

resource storageFunc 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'stpocfunc${sfx}'
  location: location
  kind: 'StorageV2'
  sku: {
    name: 'Standard_LRS'
  }
  properties: {
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-01-01' = {
  parent: storageFunc
  name: 'default'
}

resource deploymentContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-01-01' = {
  parent: blobService
  name: 'deploymentpackage'
}

output name string = storageFunc.name
output id string = storageFunc.id
output primaryBlobEndpoint string = storageFunc.properties.primaryEndpoints.blob
