# Despliegue de Apereo CAS Server en Azure

Este proyecto proporciona todo lo necesario para desplegar el servidor CAS (Central Authentication Service) de Apereo versión 7.3.1 en Azure usando contenedores Docker.

## 📋 Tabla de Contenidos

- [Requisitos Previos](#requisitos-previos)
- [Estructura del Proyecto](#estructura-del-proyecto)
- [Opciones de Despliegue](#opciones-de-despliegue)
- [Pruebas Locales](#pruebas-locales)
- [Despliegue en Azure](#despliegue-en-azure)
  - [Opción 1: Azure Container Instances (ACI)](#opción-1-azure-container-instances-aci)
  - [Opción 2: Azure App Service](#opción-2-azure-app-service)
- [Configuración](#configuración)
- [Monitoreo y Logs](#monitoreo-y-logs)
- [Troubleshooting](#troubleshooting)

## 🔧 Requisitos Previos

- **Azure CLI**: [Instalar Azure CLI](https://docs.microsoft.com/en-us/cli/azure/install-azure-cli)
- **Docker Desktop**: [Instalar Docker](https://www.docker.com/products/docker-desktop)
- **Cuenta de Azure** con permisos para crear recursos
- **PowerShell 7+** (para Windows)

### Verificar instalaciones

```powershell
# Verificar Azure CLI
az --version

# Verificar Docker
docker --version

# Login en Azure
az login
```

## 📁 Estructura del Proyecto

```
cas-server-docker/
├── Dockerfile                    # Imagen Docker personalizada de CAS
├── docker-compose.yml            # Configuración para pruebas locales
├── .dockerignore                 # Archivos a ignorar en build
├── .env.example                  # Ejemplo de variables de entorno
├── deploy-to-aci.ps1            # Script PowerShell para ACI
├── deploy-to-appservice.ps1     # Script PowerShell para App Service
├── deploy-aci.bicep             # Template Bicep para ACI
├── deploy-appservice.bicep      # Template Bicep para App Service
└── README.md                     # Esta documentación
```

## 🚀 Opciones de Despliegue

### Comparación de opciones

| Característica | Azure Container Instances | Azure App Service |
|----------------|--------------------------|-------------------|
| **Costo** | Bajo (pago por uso) | Medio (plan dedicado) |
| **Escalabilidad** | Manual | Automática |
| **SSL/TLS** | Manual | Incluido (certificado gratuito) |
| **Dominio personalizado** | Requiere configuración adicional | Integrado |
| **Complejidad** | Baja | Media |
| **Mejor para** | Desarrollo/Pruebas | Producción |

## 🧪 Pruebas Locales

### 1. Clonar o preparar el proyecto

```powershell
cd c:\Users\misantibanez\OneDrive - Microsoft\Documents\MSFT\Repos\cas-server-docker
```

### 2. Ejecutar con Docker directamente

```powershell
# Opción 1: Usar imagen oficial directamente
docker pull apereo/cas:7.3.1
docker run --rm -e SERVER_SSL_ENABLED=false -e SERVER_PORT=8080 -p 8080:8080 --name casserver apereo/cas:7.3.1

# Opción 2: Build local y ejecución
docker build -t cas-server:local .
docker run --rm -e SERVER_SSL_ENABLED=false -e SERVER_PORT=8080 -p 8080:8080 --name casserver cas-server:local
```

### 3. Ejecutar con Docker Compose

```powershell
# Iniciar servicio
docker-compose up -d

# Ver logs
docker-compose logs -f

# Detener servicio
docker-compose down
```

### 4. Verificar funcionamiento

Abrir navegador en: `http://localhost:8080/cas/login`

## ☁️ Despliegue en Azure

### Opción 1: Azure Container Instances (ACI)

Azure Container Instances es ideal para desarrollo, pruebas y cargas de trabajo simples.

#### Usando PowerShell Script

```powershell
# Configurar variables
$resourceGroup = "cas-server-rg"
$acrName = "casserveracr"  # Debe ser único globalmente (solo letras y números)
$location = "eastus"

# Ejecutar deployment
.\deploy-to-aci.ps1 -ResourceGroup $resourceGroup -AcrName $acrName -Location $location
```

#### Usando Bicep

```powershell
# 1. Crear Resource Group
az group create --name cas-server-rg --location eastus

# 2. Crear ACR
az acr create --resource-group cas-server-rg --name casserveracr --sku Basic --admin-enabled true

# 3. Build y push imagen
az acr build --registry casserveracr --image cas-server:7.3.1 --file Dockerfile .

# 4. Desplegar con Bicep
az deployment group create `
  --resource-group cas-server-rg `
  --template-file deploy-aci.bicep `
  --parameters acrName=casserveracr
```

### Opción 2: Azure App Service

Azure App Service es recomendado para producción con escalabilidad automática y SSL incluido.

#### Usando PowerShell Script

```powershell
# Configurar variables
$resourceGroup = "cas-server-rg"
$acrName = "casserveracr"  # Debe ser único globalmente
$location = "eastus"
$appServiceName = "cas-server-app-123"  # Debe ser único globalmente

# Ejecutar deployment
.\deploy-to-appservice.ps1 `
  -ResourceGroup $resourceGroup `
  -AcrName $acrName `
  -Location $location `
  -AppServiceName $appServiceName
```

#### Usando Bicep

```powershell
# 1. Crear Resource Group
az group create --name cas-server-rg --location eastus

# 2. Crear ACR
az acr create --resource-group cas-server-rg --name casserveracr --sku Basic --admin-enabled true

# 3. Build y push imagen
az acr build --registry casserveracr --image cas-server:7.3.1 --file Dockerfile .

# 4. Desplegar con Bicep
az deployment group create `
  --resource-group cas-server-rg `
  --template-file deploy-appservice.bicep `
  --parameters acrName=casserveracr appServiceName=cas-server-app-123
```

## ⚙️ Configuración

### Variables de Entorno

Copia `.env.example` a `.env` y ajusta los valores:

```bash
# Configuración del servidor
SERVER_SSL_ENABLED=false
SERVER_PORT=8080

# Configuración de Java
JAVA_OPTS=-Xms512m -Xmx2048m

# Azure Container Registry
ACR_NAME=your-acr-name

# Azure Container Instance
ACI_RESOURCE_GROUP=cas-server-rg
ACI_LOCATION=eastus
ACI_NAME=cas-server-aci

# Azure App Service
APP_SERVICE_PLAN=cas-server-plan
APP_SERVICE_NAME=cas-server-app
```

### Personalización de CAS

Para personalizar la configuración de CAS, deberás:

1. Crear un overlay basado en la [documentación oficial](https://apereo.github.io/cas/development/installation/WAR-Overlay-Installation.html)
2. Modificar el `Dockerfile` para incluir tus archivos de configuración
3. Rebuild y redeploy la imagen

## 📊 Monitoreo y Logs

### Azure Container Instances

```powershell
# Ver logs en tiempo real
az container logs --resource-group cas-server-rg --name cas-server-aci --follow

# Ver estado del container
az container show --resource-group cas-server-rg --name cas-server-aci --query "instanceView.state"
```

### Azure App Service

```powershell
# Ver logs en tiempo real
az webapp log tail --resource-group cas-server-rg --name cas-server-app

# Descargar logs
az webapp log download --resource-group cas-server-rg --name cas-server-app

# Habilitar Application Insights (recomendado)
az monitor app-insights component create `
  --app cas-server-insights `
  --location eastus `
  --resource-group cas-server-rg `
  --application-type web
```

## 🔍 Troubleshooting

### Problema: Container no inicia

**Solución:**
```powershell
# Verificar logs
az container logs --resource-group cas-server-rg --name cas-server-aci

# Verificar eventos
az container show --resource-group cas-server-rg --name cas-server-aci --query "instanceView.events"
```

### Problema: No se puede acceder a la URL

**Solución:**
1. Verificar que el container esté corriendo
2. Verificar puertos: debe ser 8080
3. Para App Service, verificar que `WEBSITES_PORT=8080` esté configurado

### Problema: Errores de memoria

**Solución:**
```powershell
# Para ACI: aumentar memoria en el script o Bicep
# Editar deploy-aci.bicep y cambiar memoryInGb de 4 a 8

# Para App Service: cambiar SKU
az appservice plan update `
  --name cas-server-plan `
  --resource-group cas-server-rg `
  --sku P1v2
```

## 🧹 Limpieza de Recursos

```powershell
# Eliminar todo el resource group
az group delete --name cas-server-rg --yes --no-wait

# O eliminar recursos específicos
az container delete --resource-group cas-server-rg --name cas-server-aci --yes
az webapp delete --resource-group cas-server-rg --name cas-server-app --yes
```

## 📚 Recursos Adicionales

- [Documentación oficial de CAS](https://apereo.github.io/cas/)
- [CAS en GitHub](https://github.com/apereo/cas)
- [Azure Container Instances](https://docs.microsoft.com/en-us/azure/container-instances/)
- [Azure App Service](https://docs.microsoft.com/en-us/azure/app-service/)
- [Docker Hub - Apereo CAS](https://hub.docker.com/r/apereo/cas)

## 📝 Notas de Seguridad

- **SSL/TLS**: En producción, siempre usa HTTPS. App Service lo proporciona automáticamente.
- **Credenciales**: Usa Azure Key Vault para almacenar secretos en producción.
- **ACR**: Considera usar Azure AD para autenticación en lugar de admin credentials.
- **Network Security**: Configura Virtual Networks y Network Security Groups según sea necesario.

## 🤝 Contribuciones

Para contribuir o reportar issues, visita el [repositorio oficial de CAS](https://github.com/apereo/cas).

## 📄 Licencia

Este proyecto usa Apereo CAS, licenciado bajo Apache License 2.0.
