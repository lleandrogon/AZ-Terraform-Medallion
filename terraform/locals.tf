locals {
  common_tags = {
    project = "AZ-Terraform-Medallion"
    environment = var.environment[0]
    managedBy = "Terraform"
  }
}