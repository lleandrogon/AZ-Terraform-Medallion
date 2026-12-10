terraform {
  required_providers {
    # Gerencia os recursos Azure declarados com o provider AzureRM.
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 4.34.0, < 5.0.0"
    }

    # Gera valores aleatórios, como sufixos de nomes e a senha do SQL.
    random = {
      source  = "hashicorp/random"
      version = "~> 3.9"
    }

    # Gerencia recursos Azure pela API ARM quando necessário, como o banco SQL gratuito.
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }

  required_version = ">= 1.9.0"
}

# Configura o provider AzureRM; features é um bloco obrigatório da configuração.
provider "azurerm" {
  features {}
}

# Usa a configuração padrão do provider AzAPI.
provider "azapi" {}
