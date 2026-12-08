#!/usr/bin/env bash
set -Eeuo pipefail

usage() {
  cat <<'USAGE'
Uso:
  bash backend/backend.sh <resource-group> <location> <storage-account> [container] [subscription-id]

Exemplo:
  bash backend/backend.sh rg-terraform-state-dev brazilsouth sttfstatedev12345 tfstate <subscription-id>
USAGE
}

if [[ ${1:-} == "-h" || ${1:-} == "--help" ]]; then
  usage
  exit 0
fi

if (( $# < 3 || $# > 5 )); then
  usage >&2
  exit 2
fi

resource_group_name=$1
location=$2
storage_account_name=$3
container_name=${4:-tfstate}
subscription_id=${5:-}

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
if ! az storage container create \
  --name "$container_name" \
  --account-name "$storage_account_name" \
  --subscription "$subscription_id" \
  --auth-mode login \
  --output none; then
  echo "Erro: falha ao criar o container. A identidade do az login precisa de Storage Blob Data Contributor na Storage Account." >&2
  exit 1
fi

echo
echo "Backend criado."
echo "Resource Group:   $resource_group_name"
echo "Storage Account:  $storage_account_name"
echo "Container:        $container_name"
echo "Subscription ID:  $subscription_id"
echo "Use esses nomes na configuração do backend azurerm. Não armazene credenciais no backend ou no código."
