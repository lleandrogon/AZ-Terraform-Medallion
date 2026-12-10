# AZ Terraform Medallion

Projeto de infraestrutura na Azure gerenciado com Terraform. A configuração prepara um Azure Data Lake Storage Gen2 com a estrutura Medallion, um Azure SQL Database configurado para a oferta gratuita, um Azure Data Factory e uma Azure Function App para concentrar as funções Bronze, Silver e Gold do ETL.

## Recursos configurados

- **Resource Group** para os recursos de dados. O ambiente e a região vêm de `terraform/variables.tf`. O ambiente padrão é `prod`.
- **Storage Account** StorageV2 com redundância LRS e Hierarchical Namespace habilitado (ADLS Gen2). O sufixo do nome é gerado pelo provider `random`.
- **Filesystem/container** `medallion`, com os diretórios `transient`, `bronze`, `silver` e `gold`.
- **Servidor lógico do Azure SQL** com sufixo aleatório e um banco General Purpose serverless criado via AzAPI com `useFreeLimit = true` e `AutoPause` ao atingir o limite gratuito.
- **Azure Data Factory**.
- **Azure Function App `etl-<sufixo>`** no plano Flex Consumption para hospedar as funções Bronze, Silver e Gold. O runtime padrão é Python 3.11.
- **Service Plan Flex Consumption** para executar a Function App e uma **Storage Account separada** com container privado para o armazenamento/deploy da Function. Essa conta não é a conta ADLS Gen2.
- **Tags comuns** (`project`, `environment` e `managedBy`) nos recursos que aceitam tags. O mapa é definido em `terraform/locals.tf` e aplicado explicitamente nos recursos compatíveis.
- **Outputs** em `terraform/output.tf` para consultar o Resource Group, a Storage Account Gen2, o servidor SQL e a URL da Function App após o apply.

Os recursos estão declarados em Terraform. Revise `terraform plan` antes de aplicar. A oferta gratuita do SQL tem limites mensais e se aplica ao banco; as Storage Accounts, o Data Factory e a Azure Function podem gerar cobranças próprias conforme uso. O login administrativo e a senha do SQL também precisam ser revisados antes do primeiro `apply`: use um nome de login aceito pelo Azure e lembre-se de que a senha gerada é armazenada no state. O nome atual do Data Factory (`adf`) é fixo e precisa ser único globalmente; altere-o se já estiver em uso.

O tier gratuito oferece uma cota mensal de compute e armazenamento. Com `AutoPause`, o banco pausa quando atinge o limite, ficando indisponível até a renovação da cota. Consulte [limites e condições da oferta Azure SQL](https://learn.microsoft.com/en-us/azure/azure-sql/database/free-tier?view=azuresql) antes de criar recursos.

## Pré-requisitos

- Terraform CLI `>= 1.9.0`
- Azure CLI
- Assinatura Azure e permissões para criar os recursos
- Registro de aplicativo (Service Principal) no Microsoft Entra ID para autenticação

O projeto usa os providers `azurerm` (versão `>= 4.34.0` e `< 5.0.0`), `random` e `azapi`. A versão mínima do AzureRM é necessária para o recurso Flex Consumption. O Terraform registra as versões selecionadas em `terraform/.terraform.lock.hcl`; mantenha esse arquivo no Git para que os colaboradores usem as mesmas versões. No fluxo normal, basta executar `terraform init`. Use `terraform init -upgrade` somente quando quiser atualizar as versões selecionadas dos providers.

## Autenticação

As variáveis de ambiente usadas pelo AzureRM provider são:

| Variável | Valor |
| --- | --- |
| `ARM_CLIENT_ID` | Application (client) ID do registro de aplicativo |
| `ARM_CLIENT_SECRET` | Value do client secret; não use o Secret ID |
| `ARM_SUBSCRIPTION_ID` | ID da assinatura Azure |
| `ARM_TENANT_ID` | ID do tenant Microsoft Entra |

Preencha localmente `scripts/var.ps1` ou `scripts/var.sh`. Use os arquivos `scripts/var.example.ps1` e `scripts/var.example.sh` como referência. Carregue as variáveis na mesma sessão do terminal em que vai rodar Terraform:

PowerShell, a partir da raiz do repositório:

```powershell
. .\scripts\var.ps1
$env:ARM_USE_AZUREAD = "true"
```

Bash:

```bash
source ./scripts/var.sh
export ARM_USE_AZUREAD=true
```

Não coloque segredos nos arquivos de exemplo nem no Git. A senha aleatória do administrador SQL e a chave da Storage Account de runtime ficam armazenadas no state do Terraform; mantenha o acesso ao backend restrito. O backend remoto usa Microsoft Entra ID. O `ARM_USE_AZUREAD` configura a autenticação do backend; o acesso de dados às APIs do Data Lake é uma permissão separada.

## Backend remoto

O state remoto é armazenado em um container Blob. Cada pessoa que clonar o projeto deve criar seu próprio backend e configurar `terraform/backend.tf` com os valores desse backend antes de executar `terraform init`. Não use o backend de outra pessoa: o state contém informações da infraestrutura e pode incluir dados sensíveis.

Os scripts `backend/backend.ps1` e `backend/backend.sh` fazem o bootstrap de um backend: criam Resource Group, Storage Account e container (por padrão, `tfstate`), habilitam versionamento e atribuem **Storage Blob Data Contributor** ao Service Principal indicado por `ARM_CLIENT_ID`. A identidade autenticada com `az login` precisa de permissões para criar os recursos e atribuições RBAC.

Exemplo no PowerShell, a partir da raiz do repositório:

```powershell
. .\scripts\var.ps1
az login
az account set --subscription "<subscription-id>"
& .\backend\backend.ps1 `
  -ResourceGroupName "rg-terraform-state-dev" `
  -Location "brazilsouth" `
  -StorageAccountName "sttfstatedev12345"
```

O nome da Storage Account precisa ser único globalmente; substitua o exemplo por um nome disponível.

Depois de executar o script, use os nomes informados por ele para preencher `resource_group_name`, `storage_account_name` e `container_name` em `terraform/backend.tf`. O parâmetro `key` não é criado pelo script: escolha um nome para o blob do state, único para este projeto e ambiente. Esses campos são identificadores do backend, não credenciais. A autenticação é feita pelo Microsoft Entra ID, usando as variáveis `ARM_*` ou a sessão Azure CLI configurada para o Terraform.

Exemplo no Bash:

```bash
source ./scripts/var.sh
az login
az account set --subscription "<subscription-id>"
bash ./backend/backend.sh rg-terraform-state-dev brazilsouth sttfstatedev12345
```

O script atribui acesso ao backend no container configurado (por padrão, `tfstate`). Essa função não concede, por si só, acesso de dados à Storage Account ADLS Gen2 criada pelo projeto. Se usar autenticação Entra ID para filesystem e diretórios, configure `storage_use_azuread = true` no provider `azurerm` e conceda ao Service Principal **Storage Blob Data Contributor** na Storage Account do Data Lake.

## Inicializar e aplicar

Carregue as variáveis conforme a seção de autenticação e rode Terraform dentro de `terraform/`:

```powershell
cd .\terraform
terraform init
terraform fmt
terraform validate
terraform plan -var='environment=["dev"]'
```

O exemplo usa `dev` para evitar aplicar no ambiente padrão, que é `prod`. Revise o plano, os nomes, as permissões e os custos antes de criar recursos. Use o mesmo valor de ambiente no `apply`:

```powershell
terraform apply -var='environment=["dev"]'
```

A Function App recebe um nome globalmente único com sufixo aleatório. O runtime e sua versão podem ser ajustados em `terraform/variables.tf` (`function_runtime_name` e `function_runtime_version`). A infraestrutura cria a Function App, mas o código das funções Bronze, Silver e Gold precisa ser publicado separadamente. Os outputs podem ser consultados depois do apply com `terraform output`.

## Estrutura do projeto

```text
.
├── backend/
│   ├── backend.ps1
│   └── backend.sh
├── scripts/
│   ├── var.example.ps1
│   └── var.example.sh
└── terraform/
    ├── .terraform.lock.hcl
    ├── backend.tf
    ├── locals.tf
    ├── main.tf
    ├── output.tf
    ├── provider.tf
    ├── random.tf
    └── variables.tf
```

O arquivo `terraform/.terraform.lock.hcl`, gerado pelo `terraform init`, também deve ser mantido no Git. O diretório `terraform/.terraform/` é cache local e não deve ser versionado.
