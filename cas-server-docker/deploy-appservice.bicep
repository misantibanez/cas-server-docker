// Despliegue de CAS Server usando Bicep en Azure App Service

@description('Ubicación de los recursos')
param location string = 'eastus'

@description('Nombre del Azure Container Registry')
param acrName string

@description('Nombre del App Service Plan')
param appServicePlanName string = 'cas-server-plan'

@description('Nombre del App Service')
param appServiceName string = 'cas-server-app'

@description('Tag de la imagen Docker')
param imageTag string = '7.3.1'

@description('SKU del App Service Plan')
@allowed([
  'B1'
  'B2'
  'B3'
  'S1'
  'S2'
  'S3'
  'P1v2'
  'P2v2'
  'P3v2'
])
param appServicePlanSku string = 'B2'

// Reference to existing ACR
resource acr 'Microsoft.ContainerRegistry/registries@2023-01-01-preview' existing = {
  name: acrName
}

// App Service Plan
resource appServicePlan 'Microsoft.Web/serverfarms@2023-01-01' = {
  name: appServicePlanName
  location: location
  kind: 'linux'
  properties: {
    reserved: true
  }
  sku: {
    name: appServicePlanSku
  }
}

// App Service
resource appService 'Microsoft.Web/sites@2023-01-01' = {
  name: appServiceName
  location: location
  properties: {
    serverFarmId: appServicePlan.id
    siteConfig: {
      linuxFxVersion: 'DOCKER|${acr.properties.loginServer}/cas-server:${imageTag}'
      appSettings: [
        {
          name: 'DOCKER_REGISTRY_SERVER_URL'
          value: 'https://${acr.properties.loginServer}'
        }
        {
          name: 'DOCKER_REGISTRY_SERVER_USERNAME'
          value: acr.listCredentials().username
        }
        {
          name: 'DOCKER_REGISTRY_SERVER_PASSWORD'
          value: acr.listCredentials().passwords[0].value
        }
        {
          name: 'WEBSITES_ENABLE_APP_SERVICE_STORAGE'
          value: 'false'
        }
        {
          name: 'WEBSITES_PORT'
          value: '8080'
        }
        {
          name: 'SERVER_SSL_ENABLED'
          value: 'false'
        }
        {
          name: 'SERVER_PORT'
          value: '8080'
        }
      ]
      appCommandLine: ''
      alwaysOn: true
      httpLoggingEnabled: true
      logsDirectorySizeLimit: 35
    }
    httpsOnly: true
  }
}

// Outputs
output appServiceUrl string = 'https://${appService.properties.defaultHostName}'
output casLoginUrl string = 'https://${appService.properties.defaultHostName}/cas/login'
output appServiceName string = appService.name
