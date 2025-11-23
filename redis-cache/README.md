# Azure Cache for Redis - CAS Session Storage

Este directorio contiene la infraestructura para desplegar Azure Cache for Redis que se utilizará para almacenar los service tickets de CAS.

## 🎯 Propósito

Redis almacenará:
- Session ID (UUID) como clave
- Service Ticket de CAS
- Username
- Timestamp de creación
- Atributos adicionales del usuario

## 📋 Prerequisitos

- Azure CLI instalado y autenticado (`az login`)
- PowerShell 7+
- Permisos de contribuidor en la suscripción de Azure

## 🚀 Despliegue

### Opción 1: Usando PowerShell Script (Recomendado)

```powershell
# Despliegue básico (usa valores por defecto)
.\deploy-redis.ps1

# Despliegue con parámetros personalizados
.\deploy-redis.ps1 `
  -ResourceGroup "cas-server-rg" `
  -Location "eastus" `
  -RedisCacheName "cas-redis-cache" `
  -RedisSku "Basic" `
  -RedisFamily "C0" `
  -RedisCapacity 0
```

### Opción 2: Usando Azure CLI directamente

```powershell
az deployment group create `
  --resource-group cas-server-rg `
  --template-file deploy-redis.bicep `
  --parameters location=eastus redisSku=Basic redisFamily=C0 redisCapacity=0
```

## 💰 SKUs Disponibles

| SKU | Family | Capacity | Memoria | Precio Aprox/Mes |
|-----|--------|----------|---------|------------------|
| Basic | C0 | 0 | 250 MB | $16 |
| Basic | C1 | 1 | 1 GB | $55 |
| Basic | C2 | 2 | 2.5 GB | $110 |
| Standard | C0 | 0 | 250 MB | $40 |
| Standard | C1 | 1 | 1 GB | $80 |

**Recomendación para desarrollo/testing:** Basic C0

## 🔐 Información de Conexión

Después del despliegue, el script generará un archivo `.env` con:

```env
REDIS_HOST=cas-redis-xxxxx.redis.cache.windows.net
REDIS_PORT=6380
REDIS_PASSWORD=xxxxxxxxxxxxxxxxxxxxx
REDIS_CONNECTION_STRING=cas-redis-xxxxx.redis.cache.windows.net:6380,password=xxxxx,ssl=True,abortConnect=False
```

## 📦 Integración con Flask App

### 1. Agregar dependencia

Actualizar `sample-app/requirements.txt`:
```
redis==5.0.0
```

### 2. Configurar en Flask

```python
import redis
import json
from datetime import timedelta

# Conectar a Redis
redis_client = redis.from_url(
    os.environ.get('REDIS_CONNECTION_STRING'),
    decode_responses=True
)

# Guardar session data
def save_session_to_redis(session_id, username, ticket, attributes):
    session_data = {
        'session_id': session_id,
        'username': username,
        'ticket': ticket,
        'attributes': attributes,
        'created_at': datetime.utcnow().isoformat()
    }
    
    # Guardar con expiración de 1 hora
    redis_client.setex(
        f"session:{session_id}",
        timedelta(hours=1),
        json.dumps(session_data)
    )

# Recuperar session data
def get_session_from_redis(session_id):
    data = redis_client.get(f"session:{session_id}")
    return json.loads(data) if data else None

# Eliminar session data
def delete_session_from_redis(session_id):
    redis_client.delete(f"session:{session_id}")
```

### 3. Configurar en App Service

```powershell
az webapp config appsettings set `
  --name cas-demo-app-7751 `
  --resource-group cas-server-rg `
  --settings REDIS_CONNECTION_STRING="<connection-string-from-env>"
```

## 🧪 Probar Conexión

```python
import redis
import os

# Test de conexión
redis_client = redis.from_url(os.environ.get('REDIS_CONNECTION_STRING'))
redis_client.ping()  # Debe retornar True
```

## 🗑️ Eliminar Recursos

```powershell
# Eliminar solo Redis Cache
az redis delete --name <redis-name> --resource-group cas-server-rg

# O eliminar todo el resource group
az group delete --name cas-server-rg --yes
```

## 📊 Monitoreo

Ver métricas en Azure Portal:
- Conexiones activas
- Uso de memoria
- Hits/Misses de cache
- Operaciones por segundo

## 🔧 Troubleshooting

### Error: Cannot connect to Redis
- Verificar que `publicNetworkAccess` está habilitado
- Verificar firewall rules
- Verificar connection string

### Error: Authentication failed
- Verificar que la password es correcta
- Regenerar access keys si es necesario

## 📖 Recursos

- [Azure Cache for Redis Documentation](https://docs.microsoft.com/azure/azure-cache-for-redis/)
- [Redis Python Client](https://redis-py.readthedocs.io/)
- [CAS Protocol Documentation](https://apereo.github.io/cas/6.6.x/protocol/CAS-Protocol.html)
