param location string

var minimalWorkflowDefinition = {
  '$schema': 'https://schema.management.azure.com/providers/Microsoft.Logic/schemas/2016-06-01/workflowdefinition.json#'
  contentVersion: '1.0.0.0'
  triggers: {
    manual: {
      type: 'Request'
      kind: 'Http'
      inputs: {
        schema: {}
      }
    }
  }
  actions: {}
  outputs: {}
}

resource laConfig 'Microsoft.Logic/workflows@2019-05-01' = {
  name: 'la-poc-config'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    state: 'Enabled'
    definition: minimalWorkflowDefinition
  }
}

resource laEncolado 'Microsoft.Logic/workflows@2019-05-01' = {
  name: 'la-poc-encolado'
  location: location
  identity: {
    type: 'SystemAssigned'
  }
  properties: {
    state: 'Enabled'
    definition: minimalWorkflowDefinition
  }
}

output laConfigName string = laConfig.name
output laConfigPrincipalId string = laConfig.identity.principalId
output laEncoladoName string = laEncolado.name
output laEncoladoPrincipalId string = laEncolado.identity.principalId
