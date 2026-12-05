param sfx string
param location string

resource sbNamespace 'Microsoft.ServiceBus/namespaces@2022-10-01-preview' = {
  name: 'sb-poc-${sfx}'
  location: location
  sku: {
    name: 'Basic'
    tier: 'Basic'
  }
}

resource queueTransformacion 'Microsoft.ServiceBus/namespaces/queues@2022-10-01-preview' = {
  parent: sbNamespace
  name: 'transformacion'
  properties: {
    maxDeliveryCount: 3
  }
}

output namespaceName string = sbNamespace.name
output namespaceId string = sbNamespace.id
output fullyQualifiedNamespace string = '${sbNamespace.name}.servicebus.windows.net'
