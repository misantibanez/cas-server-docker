param(
    [Parameter(Mandatory=$false)]
    [string]$ResourceGroup = "cas-server-rg",
    
    [Parameter(Mandatory=$false)]
    [string]$Location = "eastus",
    
    [Parameter(Mandatory=$false)]
    [string]$RedisCacheName = "",
    
    [Parameter(Mandatory=$false)]
    [ValidateSet('Basic', 'Standard', 'Premium')]
    [string]$RedisSku = "Basic",
    
    [Parameter(Mandatory=$false)]
    [ValidateSet('C', 'P')]
    [string]$RedisFamily = "C",
    
    [Parameter(Mandatory=$false)]
    [ValidateRange(0, 6)]
    [int]$RedisCapacity = 0
)

Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "  Azure Cache for Redis - Deployment Script" -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""

# Step 1: Check if resource group exists
Write-Host "Step 1: Checking resource group..." -ForegroundColor Yellow
$rgExists = az group exists --name $ResourceGroup
if ($rgExists -eq "false") {
    Write-Host "Creating resource group '$ResourceGroup' in '$Location'..." -ForegroundColor Green
    az group create --name $ResourceGroup --location $Location
} else {
    Write-Host "Resource group '$ResourceGroup' already exists." -ForegroundColor Green
}
Write-Host ""

# Step 2: Deploy Redis Cache using Bicep
Write-Host "Step 2: Deploying Azure Cache for Redis..." -ForegroundColor Yellow

if ($RedisCacheName) {
    $deployment = az deployment group create `
        --resource-group $ResourceGroup `
        --template-file deploy-redis.bicep `
        --parameters location=$Location redisSku=$RedisSku redisFamily=$RedisFamily redisCapacity=$RedisCapacity redisCacheName=$RedisCacheName `
        --query "properties.outputs" `
        --output json | ConvertFrom-Json
} else {
    $deployment = az deployment group create `
        --resource-group $ResourceGroup `
        --template-file deploy-redis.bicep `
        --parameters location=$Location redisSku=$RedisSku redisFamily=$RedisFamily redisCapacity=$RedisCapacity `
        --query "properties.outputs" `
        --output json | ConvertFrom-Json
}

if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Failed to deploy Redis Cache" -ForegroundColor Red
    exit 1
}

Write-Host "Redis Cache deployed successfully!" -ForegroundColor Green
Write-Host ""

# Step 3: Get Redis access keys
Write-Host "Step 3: Retrieving Redis access keys..." -ForegroundColor Yellow
$redisName = $deployment.redisName.value
$keys = az redis list-keys --name $redisName --resource-group $ResourceGroup --query "primaryKey" -o tsv

if ($LASTEXITCODE -ne 0) {
    Write-Host "Error: Failed to retrieve Redis keys" -ForegroundColor Red
    exit 1
}

$redisHost = $deployment.redisHostName.value
$redisPort = $deployment.redisPort.value
$connectionString = "${redisHost}:${redisPort},password=${keys},ssl=True,abortConnect=False"

# Step 4: Display connection information
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "  Redis Connection Information" -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Redis Host Name:       $redisHost" -ForegroundColor White
Write-Host "Redis Port (SSL):      $redisPort" -ForegroundColor White
Write-Host "Redis Primary Key:     $keys" -ForegroundColor White
Write-Host ""
Write-Host "Connection String:" -ForegroundColor Yellow
Write-Host "$connectionString" -ForegroundColor Cyan
Write-Host ""

# Step 5: Save connection info to .env file
Write-Host "Step 5: Saving connection info to .env file..." -ForegroundColor Yellow
$envContent = @"
# Azure Cache for Redis Configuration
REDIS_HOST=$redisHost
REDIS_PORT=$redisPort
REDIS_PASSWORD=$keys
REDIS_CONNECTION_STRING=$connectionString
"@

$envContent | Out-File -FilePath ".env" -Encoding UTF8
Write-Host "Connection info saved to .env file" -ForegroundColor Green
Write-Host ""

Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host "  Deployment Complete!" -ForegroundColor Cyan
Write-Host "=====================================================" -ForegroundColor Cyan
Write-Host ""
Write-Host "Next Steps:" -ForegroundColor Yellow
Write-Host "1. Add 'redis' to your requirements.txt" -ForegroundColor White
Write-Host "2. Update your Flask app to use Redis connection" -ForegroundColor White
Write-Host "3. Set REDIS_CONNECTION_STRING as environment variable in App Service" -ForegroundColor White
Write-Host ""
