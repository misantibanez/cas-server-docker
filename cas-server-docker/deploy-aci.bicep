// Despliegue de CAS Server usando Bicep en Azure Container Instances

@description('Ubicación de los recursos')
param location string = 'eastus'

@description('Nombre del Azure Container Registry')
param acrName string

@description('Nombre del Container Instance')
param containerName string = 'cas-server-aci'

@description('Tag de la imagen Docker')
param imageTag string = '7.3.1'

@description('Número de CPUs')
param cpuCores int = 2

@description('Memoria en GB')
param memoryInGb int = 4

@description('DNS Label para el container')
param dnsNameLabel string = containerName

// Reference to existing ACR
resource acr 'Microsoft.ContainerRegistry/registries@2023-01-01-preview' existing = {
  name: acrName
}

// Container Instance
resource containerInstance 'Microsoft.ContainerInstance/containerGroups@2023-05-01' = {
  name: containerName
  location: location
  properties: {
    containers: [
      {
        name: 'cas-server'
        properties: {
          image: '${acr.properties.loginServer}/cas-server:${imageTag}'
          resources: {
            requests: {
              cpu: cpuCores
              memoryInGB: memoryInGb
            }
          }
          ports: [
            {
              port: 8080
              protocol: 'TCP'
            }
          ]
          environmentVariables: [
            {
              name: 'SERVER_SSL_ENABLED'
              value: 'false'
            }
            {
              name: 'SERVER_PORT'
              value: '8080'
            }
            {
              name: 'JAVA_OPTS'
              value: '-Xms512m -Xmx2048m'
            }
          ]
        }
      }
    ]
    osType: 'Linux'
    restartPolicy: 'Always'
    ipAddress: {
      type: 'Public'
      ports: [
        {
          port: 8080
          protocol: 'TCP'
        }
      ]
      dnsNameLabel: dnsNameLabel
    }
    imageRegistryCredentials: [
      {
        server: acr.properties.loginServer
        username: acr.listCredentials().username
        password: acr.listCredentials().passwords[0].value
      }
    ]
  }
}

// Outputs
output fqdn string = containerInstance.properties.ipAddress.fqdn
output ipAddress string = containerInstance.properties.ipAddress.ip
output casLoginUrl string = 'http://${containerInstance.properties.ipAddress.fqdn}:8080/cas/login'
