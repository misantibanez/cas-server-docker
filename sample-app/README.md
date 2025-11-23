# Aplicación Demo con Autenticación CAS

Esta es una aplicación web simple en Python/Flask que demuestra la integración con el servidor CAS para Single Sign-On (SSO).

## 🚀 Características

- Login/Logout con CAS
- Validación de tickets de servicio
- Sesión de usuario
- Interfaz web simple y clara
- Listo para desplegar en Azure App Service

## 📋 Requisitos Previos

- Python 3.11+
- Docker (para pruebas locales)
- Azure CLI (para deployment)
- Servidor CAS funcionando

## 🧪 Prueba Local

### Opción 1: Con Python directamente

```powershell
cd sample-app

# Crear entorno virtual
python -m venv venv
.\venv\Scripts\Activate.ps1

# Instalar dependencias
pip install -r requirements.txt

# Configurar variables de entorno
$env:CAS_SERVER="http://localhost:8080/cas"
$env:APP_URL="http://localhost:5000"

# Ejecutar aplicación
python app.py
```

Accede a: http://localhost:5000

### Opción 2: Con Docker

```powershell
cd sample-app

# Build
docker build -t cas-demo-app .

# Run
docker run -p 5000:5000 `
  -e CAS_SERVER="http://cas-server-aci.eastus.azurecontainer.io:8080/cas" `
  -e APP_URL="http://localhost:5000" `
  cas-demo-app
```

## ☁️ Desplegar en Azure

```powershell
cd ..

# Ejecutar script de deployment
.\sample-app\deploy-to-azure.ps1 `
  -ResourceGroup "cas-server-rg" `
  -AcrName "casserver1234" `
  -AppServiceName "cas-demo-app-$(Get-Random -Maximum 9999)" `
  -CasServer "http://cas-server-aci.eastus.azurecontainer.io:8080/cas"
```

## 🔐 Registrar el Servicio en CAS

Después del deployment, debes registrar la aplicación en CAS:

### 1. Crear archivo de servicio

Archivo: `cas-config/services/CasDemoApp-1003.json`

```json
{
  "@class": "org.apereo.cas.services.CasRegisteredService",
  "serviceId": "^https://cas-demo-app.*\\.azurewebsites\\.net/.*",
  "name": "CAS Demo App",
  "id": 1003,
  "description": "Aplicación demo de integración con CAS",
  "evaluationOrder": 100,
  "accessStrategy": {
    "@class": "org.apereo.cas.services.DefaultRegisteredServiceAccessStrategy",
    "enabled": true,
    "ssoEnabled": true
  }
}
```

### 2. Redesplegar CAS con el nuevo servicio

```powershell
# Build y push CAS con nueva configuración
az acr build --registry casserver1234 --image cas-server:latest --file Dockerfile .

# Restart CAS container
az container restart --resource-group cas-server-rg --name cas-server-aci
```

## 🎯 Flujo de Autenticación

1. Usuario accede a la aplicación
2. Click en "Iniciar Sesión con CAS"
3. Redirección al servidor CAS
4. Usuario ingresa credenciales (casuser/Mellon)
5. CAS valida y redirige de vuelta con un ticket
6. Aplicación valida el ticket con CAS
7. Usuario autenticado, se crea sesión
8. Usuario puede cerrar sesión (logout)

## 📝 Endpoints de la Aplicación

- `/` - Página principal
- `/login` - Inicia el flujo de login con CAS
- `/cas-callback` - Callback después de autenticación
- `/logout` - Cierra sesión
- `/health` - Health check

## 🔧 Variables de Entorno

- `CAS_SERVER` - URL del servidor CAS (ej: http://cas-server-aci.eastus.azurecontainer.io:8080/cas)
- `APP_URL` - URL pública de esta aplicación
- `SECRET_KEY` - Clave secreta para sesiones (generar en producción)
- `PORT` - Puerto donde corre la aplicación (default: 5000)

## 🐛 Troubleshooting

### Error: "service.not.authorized.sso"
**Causa:** El servicio no está registrado en CAS  
**Solución:** Registrar el servicio en CAS como se indica arriba

### Error: "Ticket validation failed"
**Causa:** El ticket ya fue usado o expiró  
**Solución:** Intentar login nuevamente

### La aplicación no redirige correctamente
**Causa:** APP_URL no coincide con la URL pública  
**Solución:** Verificar que APP_URL esté configurado correctamente

## 📖 Recursos

- [CAS Protocol](https://apereo.github.io/cas/6.6.x/protocol/CAS-Protocol.html)
- [Flask Documentation](https://flask.palletsprojects.com/)
- [Azure App Service](https://docs.microsoft.com/en-us/azure/app-service/)
