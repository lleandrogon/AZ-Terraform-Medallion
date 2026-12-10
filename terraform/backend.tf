terraform {
  backend "azurerm" {
    # Use o nome informado ao script como -ResourceGroupName (PowerShell) ou primeiro argumento (Bash).
    resource_group_name = "tfstate"
    # Use o nome informado como -StorageAccountName (PowerShell) ou terceiro argumento (Bash).
    storage_account_name = "statetf001"
    # Use -ContainerName (PowerShell) ou o quarto argumento (Bash); se omitido, o script usa "tfstate".
    container_name = "tfstate"
    # O script não gera este valor; escolha o nome do blob de state e mantenha-o único por projeto/ambiente.
    key = "demo.terraform.tfstate"
    # Autentica via Microsoft Entra ID; não recebe segredo. Carregue ARM_* ou use a sessão autenticada do Azure CLI.
    use_azuread_auth = true
  }
}
