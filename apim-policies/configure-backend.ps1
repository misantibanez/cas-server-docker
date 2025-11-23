# Script para configurar el backend de la API en APIM

param(
    [Parameter(Mandatory=$false)]
    [string]$ResourceGroup = "rg-techexcel1",
    
    [Parameter(Mandatory=$false)]
    [string]$ApimService = "apim-sigfjriidvekq",
    
    [Parameter(Mandatory=$false)]
    [string]$ApiId = "favorite-payments-api",
    
    [Parameter(Mandatory=$true)]
    [string]$BackendUrl
)

Write-Host "Configurando backend para API en APIM..." -ForegroundColor Cyan

# Obtener el subscription ID
$subscriptionId = az account show --query id -o tsv

# Configurar la URL del backend
$apiUri = "https://management.azure.com/subscriptions/$subscriptionId/resourceGroups/$ResourceGroup/providers/Microsoft.ApiManagement/service/$ApimService/apis/$ApiId`?api-version=2021-08-01"

# Obtener la configuración actual
Write-Host "[1/2] Obteniendo configuración actual..." -ForegroundColor Yellow
$currentConfig = az rest --method GET --uri $apiUri | ConvertFrom-Json

# Actualizar la URL del backend
Write-Host "[2/2] Actualizando URL del backend a: $BackendUrl" -ForegroundColor Yellow
$currentConfig.properties.serviceUrl = $BackendUrl

# Guardar la configuración actualizada
$body = $currentConfig | ConvertTo-Json -Depth 10

az rest --method PUT --uri $apiUri --body $body

Write-Host ""
Write-Host "✓ Backend configurado exitosamente" -ForegroundColor Green
Write-Host ""
Write-Host "Ahora puedes usar <base /> en la sección <backend> de tu política para usar este backend" -ForegroundColor Cyan
Write-Host ""
Write-Host "Ejemplo:" -ForegroundColor Yellow
Write-Host "  <backend>" -ForegroundColor Gray
Write-Host "      <base />" -ForegroundColor Gray
Write-Host "  </backend>" -ForegroundColor Gray
