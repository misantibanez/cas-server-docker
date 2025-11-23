# Script para desplegar CAS Server en Azure Container Instances
# Requiere: Azure CLI instalado y sesión iniciada (az login)

param(
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroup,
    
    [Parameter(Mandatory=$true)]
    [string]$AcrName,
    
    [Parameter(Mandatory=$false)]
    [string]$Location = "eastus",
    
    [Parameter(Mandatory=$false)]
    [string]$ContainerName = "cas-server-aci",
    
    [Parameter(Mandatory=$false)]
    [string]$ImageTag = "7.3.1"
)

Write-Host "=== Desplegando CAS Server en Azure Container Instances ===" -ForegroundColor Cyan

# Variables
$acrLoginServer = "$AcrName.azurecr.io"
$imageName = "$acrLoginServer/cas-server:$ImageTag"

# 1. Crear Resource Group si no existe
Write-Host "`n[1/6] Verificando Resource Group..." -ForegroundColor Yellow
$rgExists = az group exists --name $ResourceGroup
if ($rgExists -eq "false") {
    Write-Host "Creando Resource Group: $ResourceGroup" -ForegroundColor Green
    az group create --name $ResourceGroup --location $Location
} else {
    Write-Host "Resource Group ya existe: $ResourceGroup" -ForegroundColor Green
}

# 2. Crear Azure Container Registry si no existe
Write-Host "`n[2/6] Verificando Azure Container Registry..." -ForegroundColor Yellow
$acrExists = az acr show --name $AcrName --resource-group $ResourceGroup --query "name" -o tsv 2>$null
if (-not $acrExists) {
    Write-Host "Creando Azure Container Registry: $AcrName" -ForegroundColor Green
    az acr create --resource-group $ResourceGroup --name $AcrName --sku Basic --admin-enabled true
} else {
    Write-Host "ACR ya existe: $AcrName" -ForegroundColor Green
}

# 3. Build y Push de la imagen Docker
Write-Host "`n[3/6] Construyendo y subiendo imagen Docker..." -ForegroundColor Yellow
$scriptPath = Split-Path -Parent $MyInvocation.MyCommand.Path
Push-Location $scriptPath
try {
    az acr build --registry $AcrName --image "cas-server:$ImageTag" --file Dockerfile .
} finally {
    Pop-Location
}

# 4. Obtener credenciales del ACR
Write-Host "`n[4/6] Obteniendo credenciales del ACR..." -ForegroundColor Yellow
$acrUsername = az acr credential show --name $AcrName --query "username" -o tsv
$acrPassword = az acr credential show --name $AcrName --query "passwords[0].value" -o tsv

# 5. Desplegar Container Instance
Write-Host "`n[5/6] Desplegando Azure Container Instance..." -ForegroundColor Yellow
az container create `
    --resource-group $ResourceGroup `
    --name $ContainerName `
    --image $imageName `
    --os-type Linux `
    --cpu 2 `
    --memory 4 `
    --registry-login-server $acrLoginServer `
    --registry-username $acrUsername `
    --registry-password $acrPassword `
    --dns-name-label $ContainerName `
    --ports 8080 `
    --environment-variables SERVER_SSL_ENABLED=false SERVER_PORT=8080 `
    --restart-policy Always

# 6. Obtener información del deployment
Write-Host "`n[6/6] Obteniendo información del deployment..." -ForegroundColor Yellow
$fqdn = az container show --resource-group $ResourceGroup --name $ContainerName --query "ipAddress.fqdn" -o tsv
$ip = az container show --resource-group $ResourceGroup --name $ContainerName --query "ipAddress.ip" -o tsv

Write-Host "`n=== Deployment Completado ===" -ForegroundColor Green
Write-Host "FQDN: http://${fqdn}:8080" -ForegroundColor Cyan
Write-Host "IP Pública: $ip" -ForegroundColor Cyan
Write-Host "CAS Login URL: http://${fqdn}:8080/cas/login" -ForegroundColor Cyan
Write-Host "`nPara ver logs:" -ForegroundColor Yellow
Write-Host "az container logs --resource-group $ResourceGroup --name $ContainerName" -ForegroundColor White
Write-Host "`nPara eliminar recursos:" -ForegroundColor Yellow
Write-Host "az container delete --resource-group $ResourceGroup --name $ContainerName --yes" -ForegroundColor White
