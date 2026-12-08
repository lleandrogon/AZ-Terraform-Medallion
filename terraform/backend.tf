terraform {
  backend "azurerm" {
    resource_group_name = "tfstate"
    storage_account_name = "statetf001"
    container_name = "tfstate"
    key = "demo.terraform.tfstate"
  }
}