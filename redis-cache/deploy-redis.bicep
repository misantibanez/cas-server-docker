@description('Name for the Redis Cache instance')
param redisCacheName string = 'cas-redis-${uniqueString(resourceGroup().id)}'

@description('Location for all resources')
param location string = resourceGroup().location

@description('SKU for Redis Cache')
@allowed([
  'Basic'
  'Standard'
  'Premium'
])
param redisSku string = 'Basic'

@description('Size/Family for Redis Cache')
@allowed([
  'C'
  'P'
])
param redisFamily string = 'C'

@description('Capacity for Redis Cache')
@allowed([
  0
  1
  2
  3
  4
  5
  6
])
param redisCapacity int = 0

@description('Enable non-SSL port (6379)')
param enableNonSslPort bool = false

resource redisCache 'Microsoft.Cache/redis@2023-08-01' = {
  name: redisCacheName
  location: location
  properties: {
    sku: {
      name: redisSku
      family: redisFamily
      capacity: redisCapacity
    }
    enableNonSslPort: enableNonSslPort
    minimumTlsVersion: '1.2'
    publicNetworkAccess: 'Enabled'
    redisConfiguration: {
      'maxmemory-policy': 'allkeys-lru'
    }
  }
}

@description('Redis hostname for connection')
output redisHostName string = redisCache.properties.hostName

@description('Redis SSL port')
output redisPort int = redisCache.properties.sslPort

@description('Redis resource name')
output redisName string = redisCache.name
