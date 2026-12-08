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

    [string] $SubscriptionId,

    [string] $TerraformClientId = $env:ARM_CLIENT_ID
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

if ([string]::IsNullOrWhiteSpace($TerraformClientId)) {
    throw 'Informe -TerraformClientId ou carregue scripts/var.ps1 para usar ARM_CLIENT_ID.'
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
az storage container-rm create `
    --name $ContainerName `
    --storage-account $StorageAccountName `
    --resource-group $ResourceGroupName `
    --subscription $SubscriptionId `
    --public-access off `
    --output none
if ($LASTEXITCODE -ne 0) {
    throw 'Falha ao criar/confirmar o container pelo Azure Resource Manager.'
}

Write-Host 'Localizando o Service Principal do Terraform...'
$servicePrincipalObjectId = az ad sp show --id $TerraformClientId --query id --output tsv
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($servicePrincipalObjectId)) {
    throw 'Não foi possível localizar o Service Principal pelo Client ID. Verifique o registro do aplicativo e as permissões de leitura do diretório para a identidade do az login.'
}

$storageAccountResourceId = az storage account show `
    --name $StorageAccountName `
    --resource-group $ResourceGroupName `
    --subscription $SubscriptionId `
    --query id `
    --output tsv
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($storageAccountResourceId)) {
    throw 'Não foi possível obter o ID da Storage Account para criar a atribuição RBAC.'
}
$containerScope = "$storageAccountResourceId/blobServices/default/containers/$ContainerName"

Write-Host 'Verificando a função Storage Blob Data Contributor para o Terraform...'
$existingAssignmentId = az role assignment list `
    --scope $containerScope `
    --assignee-object-id $servicePrincipalObjectId `
    --query "[?roleDefinitionName=='Storage Blob Data Contributor'] | [0].id" `
    --output tsv
if ($LASTEXITCODE -ne 0) { throw 'Falha ao verificar as atribuições de função existentes.' }

if ([string]::IsNullOrWhiteSpace($existingAssignmentId)) {
    Write-Host 'Atribuindo Storage Blob Data Contributor ao Service Principal no container...'
    az role assignment create `
        --assignee-object-id $servicePrincipalObjectId `
        --assignee-principal-type ServicePrincipal `
        --role 'Storage Blob Data Contributor' `
        --scope $containerScope `
        --output none
    if ($LASTEXITCODE -ne 0) {
        throw 'Falha ao atribuir a função. A identidade do az login precisa de Owner, User Access Administrator ou Role Based Access Control Administrator neste escopo.'
    }
} else {
    Write-Host 'A função já está atribuída (diretamente ou por herança); nenhuma alteração necessária.'
}

Write-Host ''
Write-Host 'Backend criado.'
Write-Host "Resource Group:   $ResourceGroupName"
Write-Host "Storage Account:  $StorageAccountName"
Write-Host "Container:        $ContainerName"
Write-Host "Subscription ID:  $SubscriptionId"
Write-Host "Terraform SP:    $TerraformClientId"
Write-Host 'Use esses nomes na configuração do backend azurerm. Não armazene credenciais no backend ou no código.'
