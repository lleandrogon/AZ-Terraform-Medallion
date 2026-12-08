#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'USAGE'
Uso:
  bash backend/backend.sh <resource-group> <location> <storage-account> [container] [subscription-id] [terraform-client-id]

Exemplo:
  bash backend/backend.sh rg-terraform-state-dev brazilsouth sttfstatedev12345 tfstate <subscription-id> <terraform-client-id>
USAGE
}

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  usage
  exit 0
fi

if (( $# < 3 || $# > 6 )); then
  usage >&2
  exit 2
fi

resource_group_name=$1
location=$2
storage_account_name=$3
container_name=${4:-tfstate}
subscription_id=${5:-}
terraform_client_id=${6:-${ARM_CLIENT_ID:-}}

if [[ ! $storage_account_name =~ ^[a-z0-9]{3,24}$ ]]; then
  echo "Erro: o nome da Storage Account deve ter 3 a 24 letras minúsculas ou números." >&2
  exit 2
fi

if [[ ! $container_name =~ ^[a-z0-9-]{3,63}$ ]]; then
  echo "Erro: o nome do container deve ter 3 a 63 letras minúsculas, números ou hífens." >&2
  exit 2
fi

if ! command -v az >/dev/null 2>&1; then
  echo "Erro: Azure CLI (az) não foi encontrado." >&2
  exit 1
fi

if ! az account show --output none >/dev/null 2>&1; then
  echo "Erro: não há sessão Azure CLI ativa. Execute 'az login' e tente novamente." >&2
  exit 1
fi

if [[ -z $subscription_id ]]; then
  subscription_id=$(az account show --query id --output tsv)
fi

if [[ -z $terraform_client_id ]]; then
  echo "Erro: informe o Client ID do Terraform como sexto argumento ou carregue-o em ARM_CLIENT_ID." >&2
  exit 2
fi

echo "Criando ou confirmando o Resource Group '$resource_group_name'..."
az group create \
  --name "$resource_group_name" \
  --location "$location" \
  --subscription "$subscription_id" \
  --output none

echo "Criando ou confirmando a Storage Account '$storage_account_name'..."
az storage account create \
  --name "$storage_account_name" \
  --resource-group "$resource_group_name" \
  --location "$location" \
  --subscription "$subscription_id" \
  --sku Standard_LRS \
  --kind StorageV2 \
  --https-only true \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \
  --output none

echo "Habilitando versionamento de blobs..."
az storage account blob-service-properties update \
  --account-name "$storage_account_name" \
  --resource-group "$resource_group_name" \
  --subscription "$subscription_id" \
  --enable-versioning true \
  --output none

echo "Criando ou confirmando o container '$container_name'..."
if ! az storage container-rm create \
  --name "$container_name" \
  --storage-account "$storage_account_name" \
  --resource-group "$resource_group_name" \
  --subscription "$subscription_id" \
  --public-access off \
  --output none; then
  echo "Erro: falha ao criar/confirmar o container pelo Azure Resource Manager." >&2
  exit 1
fi

echo "Localizando o Service Principal do Terraform..."
if ! service_principal_object_id=$(az ad sp show --id "$terraform_client_id" --query id --output tsv); then
  echo "Erro: não foi possível localizar o Service Principal pelo Client ID. Verifique o aplicativo e as permissões de leitura do diretório para a identidade do az login." >&2
  exit 1
fi

if ! storage_account_resource_id=$(az storage account show \
  --name "$storage_account_name" \
  --resource-group "$resource_group_name" \
  --subscription "$subscription_id" \
  --query id \
  --output tsv); then
  echo "Erro: não foi possível obter o ID da Storage Account para criar a atribuição RBAC." >&2
  exit 1
fi
container_scope="${storage_account_resource_id}/blobServices/default/containers/${container_name}"

echo "Verificando a função Storage Blob Data Contributor para o Terraform..."
if ! existing_assignment_id=$(az role assignment list \
  --scope "$container_scope" \
  --assignee-object-id "$service_principal_object_id" \
  --query "[?roleDefinitionName=='Storage Blob Data Contributor'] | [0].id" \
  --output tsv); then
  echo "Erro: falha ao verificar as atribuições de função existentes." >&2
  exit 1
fi

if [[ -z $existing_assignment_id ]]; then
  echo "Atribuindo Storage Blob Data Contributor ao Service Principal no container..."
  if ! az role assignment create \
    --assignee-object-id "$service_principal_object_id" \
    --assignee-principal-type ServicePrincipal \
    --role "Storage Blob Data Contributor" \
    --scope "$container_scope" \
    --output none; then
    echo "Erro: falha ao atribuir a função. A identidade do az login precisa de Owner, User Access Administrator ou Role Based Access Control Administrator neste escopo." >&2
    exit 1
  fi
else
  echo "A função já está atribuída (diretamente ou por herança); nenhuma alteração necessária."
fi

echo
echo "Backend criado."
echo "Resource Group:   $resource_group_name"
echo "Storage Account:  $storage_account_name"
echo "Container:        $container_name"
echo "Subscription ID:  $subscription_id"
echo "Terraform SP:    $terraform_client_id"
echo "Use esses nomes na configuração do backend azurerm. Não armazene credenciais no backend ou no código."
