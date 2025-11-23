# Azure API Management - CAS Authentication Policy

Este directorio contiene la configuración necesaria para proteger tu **Favorite Payments API** en Azure API Management usando autenticación CAS (Central Authentication Service).

## 📋 Contenido

- `cas-validation-policy.xml` - Política de APIM que valida tickets CAS
- `deploy-apim-policy.ps1` - Script de PowerShell para desplegar la política
- `README.md` - Este archivo

## 🎯 Qué hace esta política

La política intercepta todas las peticiones a tu API y:

1. ✅ Extrae el ticket CAS del header `Authorization: Bearer {ticket}` o del query parameter `?ticket={ticket}`
2. ✅ Valida el ticket contra tu servidor CAS
3. ✅ Rechaza peticiones con tickets inválidos o sin ticket (HTTP 401)
4. ✅ Agrega el username autenticado en el header `X-Authenticated-User`
5. ✅ Permite que la petición continúe al backend solo si la autenticación es exitosa

## 🚀 Pasos de Implementación

### Paso 1: Registrar el servicio en CAS

El servicio ya fue registrado automáticamente:

```
📁 cas-server-docker/cas-config/services/FavoritePaymentsAPI-1003.json
```

**Despliega el servidor CAS actualizado:**

```powershell
cd ..\cas-server-docker
.\deploy-to-aci.ps1
```

Esto reconstruirá y desplegará el contenedor CAS con el nuevo servicio registrado.

### Paso 2: Aplicar la política en APIM

```powershell
cd ..\apim-policies
.\deploy-apim-policy.ps1
```

El script aplicará automáticamente la política de validación CAS a tu API.

**Parámetros opcionales:**

```powershell
.\deploy-apim-policy.ps1 `
    -ResourceGroupName "cas-server-rg" `
    -ApimServiceName "apim-sigf3fidvaka" `
    -ApiName "favorite-payments-api"
```

## 🧪 Cómo Probar

### Opción 1: Usando Authorization Header (Recomendado)

1. **Obtener un ticket CAS:**

   Navega a esta URL en tu navegador:
   ```
   http://cas-server-aci.eastus.azurecontainer.io:8080/cas/login?service=https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api
   ```

2. **Iniciar sesión:**
   - Usuario: `casuser`
   - Contraseña: `Mellon`

3. **Copiar el ticket:**
   
   Serás redirigido a una URL como:
   ```
   https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api?ticket=ST-123-abc...
   ```
   
   Copia el valor del parámetro `ticket`.

4. **Llamar a tu API:**

   ```powershell
   $ticket = "ST-123-abc..."  # Tu ticket aquí
   
   curl -H "Authorization: Bearer $ticket" `
        -H "Ocp-Apim-Subscription-Key: tu-subscription-key" `
        https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api/tu-endpoint
   ```

### Opción 2: Usando Query Parameter

```powershell
$ticket = "ST-123-abc..."  # Tu ticket aquí

curl "https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api/tu-endpoint?ticket=$ticket" `
     -H "Ocp-Apim-Subscription-Key: tu-subscription-key"
```

### Respuestas Esperadas

**✅ Autenticación exitosa (200 OK):**
```json
{
  // Respuesta de tu API backend
}
```

El backend recibirá estos headers adicionales:
- `X-Authenticated-User: casuser`
- `X-Auth-Method: CAS`

**❌ Sin ticket (401 Unauthorized):**
```json
{
  "error": "unauthorized",
  "message": "CAS ticket is required. Provide it in Authorization header as 'Bearer {ticket}' or as 'ticket' query parameter."
}
```

**❌ Ticket inválido (401 Unauthorized):**
```json
{
  "error": "authentication_failed",
  "message": "Ticket ST-xxx not recognized"
}
```

**❌ Servidor CAS no disponible (503 Service Unavailable):**
```json
{
  "error": "cas_unavailable",
  "message": "CAS authentication service is unavailable"
}
```

## 🔧 Configuración Avanzada

### Cambiar el endpoint de validación CAS

Si cambias la URL de tu servidor CAS, edita `cas-validation-policy.xml`:

```xml
<set-url>http://TU-NUEVO-CAS-SERVER/cas/serviceValidate?service=...&ticket=...</set-url>
```

### Cambiar la URL del servicio

Si tu API está en otra URL, actualiza:

1. **En la política XML:**
   ```xml
   string serviceUrl = "https://TU-APIM.azure-api.net/TU-API";
   ```

2. **En el servicio CAS:** `FavoritePaymentsAPI-1003.json`
   ```json
   "serviceId": "^https://TU-APIM\\.azure-api\\.net/TU-API.*"
   ```

### Aplicar la política a operaciones específicas

Por defecto, la política se aplica a toda la API. Para aplicarla solo a operaciones específicas:

```powershell
az apim api operation policy create `
    --resource-group cas-server-rg `
    --service-name apim-sigf3fidvaka `
    --api-id favorite-payments-api `
    --operation-id tu-operation-id `
    --xml-policy "@cas-validation-policy.xml"
```

## 🔍 Troubleshooting

### Ver logs de APIM

```powershell
az apim diagnostic show `
    --resource-group cas-server-rg `
    --service-name apim-sigf3fidvaka `
    --diagnostic-id applicationinsights
```

### Verificar que el servicio está registrado en CAS

```powershell
# Ver logs del contenedor CAS
az container logs --name cas-server-aci --resource-group cas-server-rg

# Buscar: "Loaded [3] service(s)" - debe mostrar 3 servicios (incluyendo FavoritePaymentsAPI)
```

### Probar la validación de CAS directamente

```powershell
$ticket = "ST-123-abc..."
$service = "https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api"

curl "http://cas-server-aci.eastus.azurecontainer.io:8080/cas/serviceValidate?service=$service&ticket=$ticket"
```

Respuesta exitosa:
```xml
<cas:serviceResponse xmlns:cas='http://www.yale.edu/tp/cas'>
    <cas:authenticationSuccess>
        <cas:user>casuser</cas:user>
        <cas:attributes>
            ...
        </cas:attributes>
    </cas:authenticationSuccess>
</cas:serviceResponse>
```

## 🏗️ Arquitectura

```
┌─────────────┐
│   Cliente   │
└──────┬──────┘
       │ 1. GET /favorite-payments-api?ticket=ST-123
       ▼
┌─────────────────────────┐
│   Azure API Management  │
│  ┌──────────────────┐   │
│  │  CAS Validation  │   │ 2. Valida ticket
│  │     Policy       │◄──┼──────────┐
│  └──────────────────┘   │          │
│         │                │          │
│         │ 3. Si válido   │          ▼
│         ▼                │   ┌──────────────┐
│  ┌──────────────────┐   │   │  CAS Server  │
│  │  Backend API     │   │   │    (ACI)     │
│  │ + X-Authenticated│   │   └──────────────┘
│  │   -User: casuser │   │
│  └──────────────────┘   │
└─────────────────────────┘
```

## 📚 Referencias

- [Azure API Management Policies](https://learn.microsoft.com/en-us/azure/api-management/api-management-policies)
- [CAS Protocol Specification](https://apereo.github.io/cas/7.1.x/protocol/CAS-Protocol-Specification.html)
- [CAS Service Management](https://apereo.github.io/cas/7.1.x/services/Service-Management.html)

## 🔐 Seguridad

### Mejores Prácticas Implementadas

✅ Validación server-side del ticket contra CAS  
✅ Headers de autenticación agregados al backend  
✅ Mensajes de error descriptivos pero seguros  
✅ Timeout configurado para llamadas a CAS (10s)  
✅ Manejo de errores robusto  

### Consideraciones Adicionales

- 🔒 Los tickets CAS son de un solo uso - cada petición necesita un nuevo ticket
- ⏱️ Los tickets expiran rápidamente (típicamente 10 segundos)
- 🌐 Para APIs de larga duración, considera implementar JWT después de la validación inicial
- 🔑 Considera agregar la subscription key de APIM como segundo factor de autenticación

## 🎯 Próximos Pasos

Para un flujo más robusto en producción, considera:

1. **Implementar JWT tokens:**
   - Validar con CAS una vez
   - Generar JWT de larga duración
   - Usar JWT para peticiones subsecuentes

2. **Agregar Redis para cache de validaciones:**
   - Cachear tickets ya validados
   - Reducir llamadas al servidor CAS

3. **Implementar refresh tokens:**
   - Permitir renovación de sesión sin re-autenticación

Si necesitas ayuda para implementar alguna de estas mejoras, ¡solo pregunta! 🚀
