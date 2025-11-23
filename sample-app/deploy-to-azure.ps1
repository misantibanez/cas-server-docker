# Script para desplegar la aplicación demo en Azure App Service

param(
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroup,
    
    [Parameter(Mandatory=$true)]
    [string]$AcrName,
    
    [Parameter(Mandatory=$false)]
    [string]$Location = "eastus",
    
    [Parameter(Mandatory=$false)]
    [string]$AppServicePlan = "cas-demo-app-plan",
    
    [Parameter(Mandatory=$false)]
    [string]$PlanResourceGroup = $null,
    
    [Parameter(Mandatory=$false)]
    [string]$AppServiceName = "cas-demo-app",
    
    [Parameter(Mandatory=$false)]
    [string]$CasServer = "http://cas-server-aci.eastus.azurecontainer.io:8080/cas"
)

Write-Host "=== Desplegando App Demo con CAS en Azure ===" -ForegroundColor Cyan

$acrLoginServer = "$AcrName.azurecr.io"
$imageName = "$acrLoginServer/cas-demo-app:latest"

# 1. Verificar Resource Group
Write-Host "`n[1/6] Verificando Resource Group..." -ForegroundColor Yellow
$rgExists = az group exists --name $ResourceGroup
if ($rgExists -eq "false") {
    Write-Host "Creando Resource Group: $ResourceGroup" -ForegroundColor Green
    az group create --name $ResourceGroup --location $Location
} else {
    Write-Host "Resource Group ya existe: $ResourceGroup" -ForegroundColor Green
}

# 2. Build y Push de la imagen
Write-Host "`n[2/6] Construyendo y subiendo imagen Docker..." -ForegroundColor Yellow
az acr build --registry $AcrName --image "cas-demo-app:latest" --file Dockerfile .

# 3. Verificar App Service Plan
Write-Host "`n[3/6] Verificando App Service Plan..." -ForegroundColor Yellow
$planRg = if ($PlanResourceGroup) { $PlanResourceGroup } else { $ResourceGroup }
$planId = az appservice plan show --name $AppServicePlan --resource-group $planRg --query "id" -o tsv 2>$null
if ($planId) {
    Write-Host "Usando App Service Plan: $AppServicePlan" -ForegroundColor Green
    Write-Host "  Resource Group: $planRg" -ForegroundColor Gray
} else {
    Write-Host "Error: App Service Plan '$AppServicePlan' no encontrado en '$planRg'" -ForegroundColor Red
    exit 1
}

# 4. Obtener credenciales del ACR
Write-Host "`n[4/6] Obteniendo credenciales del ACR..." -ForegroundColor Yellow
$acrUsername = az acr credential show --name $AcrName --query "username" -o tsv
$acrPassword = az acr credential show --name $AcrName --query "passwords[0].value" -o tsv

# 5. Crear Web App
Write-Host "`n[5/6] Creando/Actualizando Web App..." -ForegroundColor Yellow
$webAppExists = az webapp show --name $AppServiceName --resource-group $ResourceGroup --query "name" -o tsv 2>$null

if (-not $webAppExists) {
    az webapp create `
        --resource-group $ResourceGroup `
        --plan $planId `
        --name $AppServiceName `
        --deployment-container-image-name $imageName
}

# 6. Configurar Web App
Write-Host "`n[6/6] Configurando Web App..." -ForegroundColor Yellow

# Configurar container
az webapp config container set `
    --name $AppServiceName `
    --resource-group $ResourceGroup `
    --docker-custom-image-name $imageName `
    --docker-registry-server-url "https://$acrLoginServer" `
    --docker-registry-server-user $acrUsername `
    --docker-registry-server-password $acrPassword

# Obtener URL de la app
$appUrl = az webapp show --resource-group $ResourceGroup --name $AppServiceName --query "defaultHostName" -o tsv
$appFullUrl = "https://$appUrl"

# Configurar variables de entorno
az webapp config appsettings set `
    --resource-group $ResourceGroup `
    --name $AppServiceName `
    --settings `
        CAS_SERVER=$CasServer `
        APP_URL=$appFullUrl `
        SECRET_KEY="$(New-Guid)" `
        WEBSITES_PORT=5000 `
        PORT=5000

# Habilitar logs
az webapp log config `
    --name $AppServiceName `
    --resource-group $ResourceGroup `
    --docker-container-logging filesystem

Write-Host "`n=== Deployment Completado ===" -ForegroundColor Green
Write-Host "App URL: $appFullUrl" -ForegroundColor Cyan
Write-Host "CAS Server: $CasServer" -ForegroundColor Cyan
Write-Host "`nIMPORTANTE: Registra este servicio en CAS:" -ForegroundColor Yellow
Write-Host "Service ID: ^https://$appUrl/.*" -ForegroundColor White
Write-Host "`nPara ver logs:" -ForegroundColor Yellow
Write-Host "az webapp log tail --resource-group $ResourceGroup --name $AppServiceName" -ForegroundColor White
Write-Host "`nCredenciales de prueba CAS:" -ForegroundColor Yellow
Write-Host "Usuario: casuser" -ForegroundColor White
Write-Host "Password: Mellon" -ForegroundColor White
