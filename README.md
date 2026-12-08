# AZ Terraform Medallion

Projeto para provisionar infraestrutura na Azure com Terraform. O código Terraform ainda será iniciado; este README registra apenas a configuração inicial de autenticação.

## Pré-requisitos

- Terraform CLI
- Azure CLI
- Uma assinatura Azure e acesso ao Microsoft Entra ID

## Autenticação local

Este projeto usa as variáveis de ambiente do AzureRM provider para autenticar com um Service Principal:

| Variável | Valor no Azure |
| --- | --- |
| `ARM_CLIENT_ID` | **Application (client) ID** do registro de aplicativo |
| `ARM_CLIENT_SECRET` | **Value** do client secret (não o Secret ID) |
| `ARM_SUBSCRIPTION_ID` | ID da assinatura Azure |
| `ARM_TENANT_ID` | ID do tenant (diretório) Microsoft Entra |

Para criar as credenciais, registre um aplicativo em **Microsoft Entra ID → App registrations**. Em seguida, copie o Application (client) ID em **Overview** e crie um segredo em **Certificates & secrets → Client secrets**. O Value do segredo só pode ser copiado quando ele é criado. Conceda ao aplicativo uma função apropriada na assinatura em **Subscriptions → [assinatura] → Access control (IAM)**; a função necessária depende dos recursos que o Terraform vier a gerenciar.

Preencha os arquivos locais `scripts/var.ps1` (PowerShell) ou `scripts/var.sh` (Bash) com esses valores. Os arquivos de exemplo mostram o formato esperado:

- `scripts/var.example.ps1`
- `scripts/var.example.sh`

Não coloque credenciais nos arquivos de exemplo, no README ou em arquivos enviados ao Git. Os arquivos `var.ps1` e `var.sh` estão listados no `.gitignore`. Se algum segredo for exposto ou enviado ao repositório, revogue-o no Entra ID e crie outro.

### Carregar as variáveis

Na raiz do repositório, carregue o arquivo correspondente no terminal que será usado para executar o Terraform.

PowerShell:

```powershell
. .\scripts\var.ps1
```

Bash:

```bash
source ./scripts/var.sh
```

As variáveis ficam disponíveis apenas nessa sessão do terminal. Carregue-as novamente em uma nova sessão.

## Estrutura atual

```text
.
├── backend/
│   ├── backend.ps1
│   └── backend.sh
├── scripts/
│   ├── var.example.ps1
│   ├── var.example.sh
│   ├── var.ps1
│   └── var.sh
└── terraform/
```

O diretório `terraform/` será preenchido quando o código de infraestrutura começar.

## Backend remoto do Terraform

O estado do Terraform será armazenado em um Azure Blob Storage. O script `backend/backend.ps1` prepara a infraestrutura inicial (bootstrap), que precisa existir antes de configurar o backend no Terraform. Ele cria um Resource Group, uma Storage Account e o container `tfstate`; também habilita versionamento de blobs. A conta exige HTTPS, TLS 1.2 ou superior e não permite acesso público anônimo aos blobs.

Antes de executar `terraform init`, abra `terraform/backend.tf` e ajuste `resource_group_name`, `storage_account_name`, `container_name` e `key` para os valores do backend que você criou. Esses campos identificam o local e o nome do arquivo de state; não são credenciais. Não adicione client secrets, access keys ou SAS tokens ao arquivo. Cada pessoa que clonar este repositório precisa apontar o backend para uma Storage Account à qual tenha acesso.

O script usa a sessão do Azure CLI para criar os recursos e o container. Entre primeiro com `az login` e confira a assinatura ativa com `az account show`. A identidade conectada precisa de permissão para criar recursos e da função **Storage Blob Data Contributor** na Storage Account para criar o container. O nome da Storage Account deve ser único globalmente no Azure, ter de 3 a 24 caracteres e conter apenas letras minúsculas e números.

Há uma versão para PowerShell (`backend/backend.ps1`) e uma para Bash (`backend/backend.sh`). Ambas criam a mesma infraestrutura.

Exemplo no PowerShell, executado na raiz do repositório (substitua os nomes e a região pelos seus):

```powershell
az login
az account set --subscription "<subscription-id>"
& .\backend\backend.ps1 `
  -ResourceGroupName "rg-terraform-state-dev" `
  -Location "brazilsouth" `
  -StorageAccountName "sttfstatedev12345"
```

Troque `sttfstatedev12345` por um nome disponível globalmente no Azure.

No Bash, execute a partir da raiz do repositório. O quinto argumento (assinatura) é opcional; se omitido, será usada a assinatura atual do Azure CLI.

```bash
az login
az account set --subscription "<subscription-id>"
bash ./backend/backend.sh rg-terraform-state-dev brazilsouth sttfstatedev12345
```

O script não cria atribuições de função. Para inicializar e operar o backend usando o Service Principal configurado em `scripts/var.ps1`, atribua também a ele **Storage Blob Data Contributor** na Storage Account e habilite a autenticação Entra ID do backend (`ARM_USE_AZUREAD=true`) na sessão antes de executar o Terraform. A identidade que roda o Terraform ainda precisa das permissões de controle de recursos apropriadas para os recursos que o código vier a gerenciar.

O estado pode conter dados sensíveis. Restrinja o acesso ao container e não habilite acesso público. A documentação do backend Azure descreve autenticação, armazenamento do state e locking por lease do Blob: [Store Terraform state in Azure Storage](https://learn.microsoft.com/en-us/azure/terraform/terraform-backend).

