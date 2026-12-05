@description('Sufijo único de la PoC')
param sfx string

param location string

resource storageSftp 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'stpocsftp${sfx}'
  location: location
  kind: 'StorageV2'
  sku: {
    name: 'Standard_LRS'
  }
  properties: {
    isHnsEnabled: true
    isSftpEnabled: false
    minimumTlsVersion: 'TLS1_2'
    allowBlobPublicAccess: false
  }
}

resource blobService 'Microsoft.Storage/storageAccounts/blobServices@2023-01-01' = {
  parent: storageSftp
  name: 'default'
}

resource containerSasCobranzas 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-01-01' = {
  parent: blobService
  name: 'sas-cobranzas'
}

resource containerBanco1 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-01-01' = {
  parent: blobService
  name: 'banco1'
}

output name string = storageSftp.name
output id string = storageSftp.id
