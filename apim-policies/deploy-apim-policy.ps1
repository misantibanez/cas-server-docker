# ============================================================================
# Script: deploy-apim-policy.ps1
# Descripción: Despliega la política de validación CAS en Azure API Management
# ============================================================================

param(
    [Parameter(Mandatory=$false)]
    [string]$ResourceGroupName = "rg-techexcel1",
    
    [Parameter(Mandatory=$false)]
    [string]$ApimServiceName = "apim-sigfjriidvekq",
    
    [Parameter(Mandatory=$false)]
    [string]$ApiName = "favorite-payments-api",
    
    [Parameter(Mandatory=$false)]
    [string]$PolicyFilePath = "cas-validation-policy.xml"
)

Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "Deploying CAS Validation Policy to APIM" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan

# Verificar que el archivo de política existe
if (-not (Test-Path $PolicyFilePath)) {
    Write-Error "Policy file not found: $PolicyFilePath"
    exit 1
}

Write-Host "`n[Step 1/4] Reading policy file..." -ForegroundColor Yellow
$policyContent = Get-Content $PolicyFilePath -Raw
Write-Host "✓ Policy file loaded successfully" -ForegroundColor Green

Write-Host "`n[Step 2/4] Verifying APIM service exists..." -ForegroundColor Yellow
$apimExists = az apim show --name $ApimServiceName --resource-group $ResourceGroupName 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Error "APIM service '$ApimServiceName' not found in resource group '$ResourceGroupName'"
    exit 1
}
Write-Host "✓ APIM service found" -ForegroundColor Green

Write-Host "`n[Step 3/4] Verifying API exists..." -ForegroundColor Yellow
$apiExists = az apim api show --api-id $ApiName --service-name $ApimServiceName --resource-group $ResourceGroupName 2>&1
if ($LASTEXITCODE -ne 0) {
    Write-Error "API '$ApiName' not found in APIM service '$ApimServiceName'"
    Write-Host "`nAvailable APIs:" -ForegroundColor Cyan
    az apim api list --service-name $ApimServiceName --resource-group $ResourceGroupName --query "[].{Name:name, DisplayName:displayName, Path:path}" -o table
    exit 1
}
Write-Host "✓ API found" -ForegroundColor Green

Write-Host "`n[Step 4/4] Applying CAS validation policy to API..." -ForegroundColor Yellow

# Crear archivo temporal con el contenido de la política
$tempFile = [System.IO.Path]::GetTempFileName()
Set-Content -Path $tempFile -Value $policyContent -Encoding UTF8

try {
    # Aplicar la política a nivel de API usando REST API
    $apiVersion = "2023-05-01-preview"
    $subscriptionId = (az account show --query id -o tsv)
    $policyUrl = "https://management.azure.com/subscriptions/$subscriptionId/resourceGroups/$ResourceGroupName/providers/Microsoft.ApiManagement/service/$ApimServiceName/apis/$ApiName/policies/policy?api-version=$apiVersion"
    
    # Crear el body JSON con el contenido de la política
    $policyBody = @{
        properties = @{
            value = $policyContent
            format = "rawxml"
        }
    } | ConvertTo-Json -Depth 10
    
    $policyBodyFile = [System.IO.Path]::GetTempFileName()
    Set-Content -Path $policyBodyFile -Value $policyBody -Encoding UTF8
    
    # Aplicar la política usando az rest
    az rest --method put --url $policyUrl --body "@$policyBodyFile" --headers "Content-Type=application/json"
    
    Remove-Item $policyBodyFile -ErrorAction SilentlyContinue
    
    if ($LASTEXITCODE -eq 0) {
        Write-Host "✓ Policy applied successfully!" -ForegroundColor Green
    } else {
        Write-Error "Failed to apply policy"
        exit 1
    }
} finally {
    # Limpiar archivo temporal
    Remove-Item $tempFile -ErrorAction SilentlyContinue
}

Write-Host "`n=====================================" -ForegroundColor Cyan
Write-Host "Deployment Summary" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "APIM Service: $ApimServiceName" -ForegroundColor White
Write-Host "API: $ApiName" -ForegroundColor White
Write-Host "Policy: CAS Validation Policy" -ForegroundColor White
Write-Host "Status: Applied ✓" -ForegroundColor Green

Write-Host "`n=====================================" -ForegroundColor Cyan
Write-Host "Testing Instructions" -ForegroundColor Cyan
Write-Host "=====================================" -ForegroundColor Cyan
Write-Host "1. Get a CAS Service Ticket:" -ForegroundColor Yellow
Write-Host "   - Navigate to: http://cas-server-aci.eastus.azurecontainer.io:8080/cas/login?service=https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api"
Write-Host "   - Login with: casuser / Mellon"
Write-Host "   - Copy the 'ticket' parameter from the redirect URL"
Write-Host ""
Write-Host "2. Call your API with the ticket:" -ForegroundColor Yellow
Write-Host "   curl -H `"Authorization: Bearer ST-xxx-your-ticket`" https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api/your-endpoint"
Write-Host ""
Write-Host "3. Or using query parameter:" -ForegroundColor Yellow
Write-Host "   curl `"https://apim-sigf3fidvaka.azure-api.net/favorite-payments-api/your-endpoint?ticket=ST-xxx-your-ticket`""
Write-Host ""

Write-Host "`nNote: Remember to redeploy your CAS server to register the new service!" -ForegroundColor Cyan
Write-Host "Run: cd ..\cas-server-docker && .\deploy-to-aci.ps1" -ForegroundColor Cyan
