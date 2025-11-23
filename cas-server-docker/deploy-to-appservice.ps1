# Script para desplegar CAS Server en Azure App Service
# Requiere: Azure CLI instalado y sesión iniciada (az login)

param(
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroup,
    
    [Parameter(Mandatory=$true)]
    [string]$AcrName,
    
    [Parameter(Mandatory=$false)]
    [string]$Location = "eastus",
    
    [Parameter(Mandatory=$false)]
    [string]$AppServicePlan = "cas-server-plan",
    
    [Parameter(Mandatory=$false)]
    [string]$AppServiceName = "cas-server-app",
    
    [Parameter(Mandatory=$false)]
    [string]$ImageTag = "7.3.1"
)

Write-Host "=== Desplegando CAS Server en Azure App Service ===" -ForegroundColor Cyan

# Variables
$acrLoginServer = "$AcrName.azurecr.io"
$imageName = "$acrLoginServer/cas-server:$ImageTag"

# 1. Crear Resource Group si no existe
Write-Host "`n[1/7] Verificando Resource Group..." -ForegroundColor Yellow
$rgExists = az group exists --name $ResourceGroup
if ($rgExists -eq "false") {
    Write-Host "Creando Resource Group: $ResourceGroup" -ForegroundColor Green
    az group create --name $ResourceGroup --location $Location
} else {
    Write-Host "Resource Group ya existe: $ResourceGroup" -ForegroundColor Green
}

# 2. Crear Azure Container Registry si no existe
Write-Host "`n[2/7] Verificando Azure Container Registry..." -ForegroundColor Yellow
$acrExists = az acr show --name $AcrName --resource-group $ResourceGroup --query "name" -o tsv 2>$null
if (-not $acrExists) {
    Write-Host "Creando Azure Container Registry: $AcrName" -ForegroundColor Green
    az acr create --resource-group $ResourceGroup --name $AcrName --sku Basic --admin-enabled true
} else {
    Write-Host "ACR ya existe: $AcrName" -ForegroundColor Green
}

# 3. Build y Push de la imagen Docker
Write-Host "`n[3/7] Construyendo y subiendo imagen Docker..." -ForegroundColor Yellow
az acr build --registry $AcrName --image "cas-server:$ImageTag" --file Dockerfile .

# 4. Crear App Service Plan
Write-Host "`n[4/7] Creando App Service Plan..." -ForegroundColor Yellow
$planExists = az appservice plan show --name $AppServicePlan --resource-group $ResourceGroup --query "name" -o tsv 2>$null
if (-not $planExists) {
    Write-Host "Creando App Service Plan: $AppServicePlan" -ForegroundColor Green
    az appservice plan create `
        --name $AppServicePlan `
        --resource-group $ResourceGroup `
        --is-linux `
        --sku B2
} else {
    Write-Host "App Service Plan ya existe: $AppServicePlan" -ForegroundColor Green
}

# 5. Obtener credenciales del ACR
Write-Host "`n[5/7] Obteniendo credenciales del ACR..." -ForegroundColor Yellow
$acrUsername = az acr credential show --name $AcrName --query "username" -o tsv
$acrPassword = az acr credential show --name $AcrName --query "passwords[0].value" -o tsv

# 6. Crear Web App
Write-Host "`n[6/7] Creando Web App..." -ForegroundColor Yellow
az webapp create `
    --resource-group $ResourceGroup `
    --plan $AppServicePlan `
    --name $AppServiceName `
    --deployment-container-image-name $imageName

# 7. Configurar Web App
Write-Host "`n[7/7] Configurando Web App..." -ForegroundColor Yellow
az webapp config container set `
    --name $AppServiceName `
    --resource-group $ResourceGroup `
    --docker-custom-image-name $imageName `
    --docker-registry-server-url "https://$acrLoginServer" `
    --docker-registry-server-user $acrUsername `
    --docker-registry-server-password $acrPassword

# Configurar variables de entorno
az webapp config appsettings set `
    --resource-group $ResourceGroup `
    --name $AppServiceName `
    --settings SERVER_SSL_ENABLED=false SERVER_PORT=8080 WEBSITES_PORT=8080

# Habilitar logs
az webapp log config `
    --name $AppServiceName `
    --resource-group $ResourceGroup `
    --docker-container-logging filesystem

# Obtener información del deployment
Write-Host "`nObteniendo información del deployment..." -ForegroundColor Yellow
$appUrl = az webapp show --resource-group $ResourceGroup --name $AppServiceName --query "defaultHostName" -o tsv

Write-Host "`n=== Deployment Completado ===" -ForegroundColor Green
Write-Host "App Service URL: https://$appUrl" -ForegroundColor Cyan
Write-Host "CAS Login URL: https://${appUrl}/cas/login" -ForegroundColor Cyan
Write-Host "`nPara ver logs:" -ForegroundColor Yellow
Write-Host "az webapp log tail --resource-group $ResourceGroup --name $AppServiceName" -ForegroundColor White
Write-Host "`nPara eliminar recursos:" -ForegroundColor Yellow
Write-Host "az webapp delete --resource-group $ResourceGroup --name $AppServiceName --yes" -ForegroundColor White
