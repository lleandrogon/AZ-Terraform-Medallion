param(
    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $ResourceGroupName,

    [Parameter(Mandatory = $true)]
    [ValidateNotNullOrEmpty()]
    [string] $Location,

    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[a-z0-9]{3,24}$')]
    [string] $StorageAccountName,

    [ValidatePattern('^[a-z0-9-]{3,63}$')]
    [string] $ContainerName = 'tfstate',

    [string] $SubscriptionId
)

$ErrorActionPreference = 'Stop'

if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
    throw 'Azure CLI (az) não foi encontrado. Instale-o e abra uma nova sessão do terminal.'
}

az account show --output none 2>$null
if ($LASTEXITCODE -ne 0) {
    throw 'Não há uma sessão Azure CLI ativa. Entre com az login e execute o script novamente.'
}

if ([string]::IsNullOrWhiteSpace($SubscriptionId)) {
    $SubscriptionId = az account show --query id --output tsv
    if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($SubscriptionId)) {
        throw 'Não foi possível identificar a assinatura atual. Informe -SubscriptionId.'
    }
}

Write-Host "Criando ou confirmando o Resource Group '$ResourceGroupName'..."
az group create `
    --name $ResourceGroupName `
    --location $Location `
    --subscription $SubscriptionId `
    --output none
if ($LASTEXITCODE -ne 0) { throw 'Falha ao criar/confirmar o Resource Group.' }

Write-Host "Criando ou confirmando a Storage Account '$StorageAccountName'..."
az storage account create `
    --name $StorageAccountName `
    --resource-group $ResourceGroupName `
    --location $Location `
    --subscription $SubscriptionId `
    --sku Standard_LRS `
    --kind StorageV2 `
    --https-only true `
    --min-tls-version TLS1_2 `
    --allow-blob-public-access false `
    --output none
if ($LASTEXITCODE -ne 0) {
    throw 'Falha ao criar/confirmar a Storage Account. O nome precisa ser único globalmente no Azure.'
}

Write-Host 'Habilitando versionamento de blobs para ajudar na recuperação de versões anteriores do state...'
az storage account blob-service-properties update `
    --account-name $StorageAccountName `
    --resource-group $ResourceGroupName `
    --subscription $SubscriptionId `
    --enable-versioning true `
    --output none
if ($LASTEXITCODE -ne 0) { throw 'Falha ao habilitar versionamento de blobs.' }

Write-Host "Criando ou confirmando o container '$ContainerName'..."
az storage container create `
    --name $ContainerName `
    --account-name $StorageAccountName `
    --subscription $SubscriptionId `
    --auth-mode login `
    --output none
if ($LASTEXITCODE -ne 0) {
    throw "Falha ao criar/confirmar o container. A identidade do az login precisa de Storage Blob Data Contributor na Storage Account."
}

Write-Host ''
Write-Host 'Backend criado.'
Write-Host "Resource Group:   $ResourceGroupName"
Write-Host "Storage Account:  $StorageAccountName"
Write-Host "Container:        $ContainerName"
Write-Host "Subscription ID:  $SubscriptionId"
Write-Host 'Use esses nomes na configuração do backend azurerm. Não armazene credenciais no backend ou no código.'
