targetScope = 'resourceGroup'

@description('Sufijo único de 5 caracteres (minúsculas/números), fijo para toda la PoC')
param sfx string = 'pb3ke'

@description('Object ID (principalId) del usuario que despliega, para darle los roles de la sección 8')
param deployerPrincipalId string

param location string = resourceGroup().location

// --- Roles RBAC usados (az role definition list --name "<nombre>") ---
var roleStorageBlobDataContributor = 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'
var roleStorageBlobDataOwner = 'b7e6dc6d-f1e8-4753-8033-0f276bb0955b'
var roleStorageQueueDataContributor = '974c5e8b-45b9-4653-ba55-5f855dd0fb88'
var roleStorageTableDataContributor = '0a9a7e1f-b9d0-4cc4-a60d-0319b160aaa3'
var roleStorageTableDataReader = '76199698-9eea-4c19-bc75-cec21354c6b6'
var roleServiceBusDataSender = '69a216fc-b8fb-44d8-bc22-1f3c2cd27a39'
var roleKeyVaultCryptoUser = '12338af0-0e69-4776-bea7-57ae8d297424'
var roleKeyVaultAdministrator = '00482a5a-887f-4fb3-b363-3b7fe8e74483'
var roleServiceBusDataReceiver = '4f6d3b9b-027b-4f4c-9142-0e5a2a2247e0'

module storageSftp 'modules/storage-sftp.bicep' = {
  name: 'storage-sftp'
  params: {
    sfx: sfx
    location: location
  }
}

module storageFunc 'modules/storage-func.bicep' = {
  name: 'storage-func'
  params: {
    sfx: sfx
    location: location
  }
}

module storageData 'modules/storage-data.bicep' = {
  name: 'storage-data'
  params: {
    sfx: sfx
    location: location
  }
}

module logicApps 'modules/logicapps.bicep' = {
  name: 'logicapps'
  params: {
    location: location
  }
}

module keyVault 'modules/keyvault.bicep' = {
  name: 'keyvault'
  params: {
    sfx: sfx
    location: location
  }
}

module serviceBus 'modules/servicebus.bicep' = {
  name: 'servicebus'
  params: {
    sfx: sfx
    location: location
  }
}

module functionApp 'modules/function.bicep' = {
  name: 'function'
  params: {
    sfx: sfx
    location: location
    storageFuncName: storageFunc.outputs.name
    storageFuncBlobEndpoint: storageFunc.outputs.primaryBlobEndpoint
    serviceBusFullyQualifiedNamespace: serviceBus.outputs.fullyQualifiedNamespace
  }
}

// ---------- RBAC: Function App ----------

resource rbacFunctionSbReceiver 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'function-sb-receiver', sfx)
  scope: resourceGroup()
  properties: {
    principalId: functionApp.outputs.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleServiceBusDataReceiver)
  }
}

resource rbacFunctionKvCrypto 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'function-kv-crypto', sfx)
  scope: resourceGroup()
  properties: {
    principalId: functionApp.outputs.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleKeyVaultCryptoUser)
  }
}

resource rbacFunctionStorageData 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageDataRef.id, 'function-storage-data-contributor')
  scope: storageDataRef
  properties: {
    principalId: functionApp.outputs.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleStorageBlobDataContributor)
  }
}

resource rbacFunctionOwnStorageBlob 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageFuncRef.id, 'function-storage-blob-owner')
  scope: storageFuncRef
  properties: {
    principalId: functionApp.outputs.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleStorageBlobDataOwner)
  }
}

resource rbacFunctionOwnStorageQueue 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageFuncRef.id, 'function-storage-queue-contributor')
  scope: storageFuncRef
  properties: {
    principalId: functionApp.outputs.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleStorageQueueDataContributor)
  }
}

resource storageFuncRef 'Microsoft.Storage/storageAccounts@2023-01-01' existing = {
  name: 'stpocfunc${sfx}'
}

resource storageDataRef 'Microsoft.Storage/storageAccounts@2023-01-01' existing = {
  name: 'stpocdata${sfx}'
}

// ---------- RBAC: Logic Apps ----------

resource rbacLaConfigTableReader 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storageDataRef.id, 'la-config-table-reader')
  scope: storageDataRef
  properties: {
    principalId: logicApps.outputs.laConfigPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleStorageTableDataReader)
  }
}

resource rbacLaEncoladoSbSender 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'la-encolado-sb-sender', sfx)
  scope: resourceGroup()
  properties: {
    principalId: logicApps.outputs.laEncoladoPrincipalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleServiceBusDataSender)
  }
}

// ---------- RBAC: usuario que despliega (para poder seguir trabajando a mano) ----------

resource rbacDeployerKvAdmin 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'deployer-kv-admin', sfx)
  scope: resourceGroup()
  properties: {
    principalId: deployerPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleKeyVaultAdministrator)
  }
}

resource rbacDeployerStorageTable 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'deployer-storage-table', sfx)
  scope: resourceGroup()
  properties: {
    principalId: deployerPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleStorageTableDataContributor)
  }
}

resource rbacDeployerStorageBlob 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'deployer-storage-blob', sfx)
  scope: resourceGroup()
  properties: {
    principalId: deployerPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleStorageBlobDataContributor)
  }
}

resource rbacDeployerSbReceiver 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'deployer-sb-receiver', sfx)
  scope: resourceGroup()
  properties: {
    principalId: deployerPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleServiceBusDataReceiver)
  }
}

resource rbacDeployerKvCrypto 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, 'deployer-kv-crypto', sfx)
  scope: resourceGroup()
  properties: {
    principalId: deployerPrincipalId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', roleKeyVaultCryptoUser)
  }
}

output laConfigName string = logicApps.outputs.laConfigName
output laEncoladoName string = logicApps.outputs.laEncoladoName
output storageDataName string = storageData.outputs.name
output storageSftpName string = storageSftp.outputs.name
output storageFuncName string = storageFunc.outputs.name
output keyVaultName string = keyVault.outputs.name
output serviceBusNamespace string = serviceBus.outputs.namespaceName
output functionAppName string = functionApp.outputs.name
