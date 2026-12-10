# Grupo que reúne os recursos do ambiente de dados.
resource "azurerm_resource_group" "data_rg" {
  name     = "${var.environment[0]}-data-resources"
  location = var.allowed_locations[0]
  tags     = local.common_tags
}

# Storage Account do Data Lake Gen2; o sufixo aleatório ajuda a manter o nome único na Azure.
resource "azurerm_storage_account" "gen2" {
  name                     = "st${random_id.suffix.hex}"
  resource_group_name      = azurerm_resource_group.data_rg.name
  location                 = azurerm_resource_group.data_rg.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  is_hns_enabled           = true
  tags                     = local.common_tags
}

# Filesystem raiz do Data Lake onde serão organizadas as camadas Medallion.
resource "azurerm_storage_data_lake_gen2_filesystem" "medallion" {
  name               = "medallion"
  storage_account_id = azurerm_storage_account.gen2.id
}

# Cria os diretórios das camadas dentro do filesystem, conforme a variável data_lake_folders.
resource "azurerm_storage_data_lake_gen2_path" "folders" {
  for_each           = var.data_lake_folders
  path               = each.value
  filesystem_name    = azurerm_storage_data_lake_gen2_filesystem.medallion.name
  storage_account_id = azurerm_storage_account.gen2.id
  resource           = "directory"
}

# Servidor lógico do Azure SQL; a senha administrativa é gerada pelo recurso random_password.
resource "azurerm_mssql_server" "database_server" {
  name                         = "sqlserver${random_id.suffix.hex}"
  resource_group_name          = azurerm_resource_group.data_rg.name
  location                     = azurerm_resource_group.data_rg.location
  version                      = "12.0"
  administrator_login          = var.sql_admin_login
  administrator_login_password = random_password.sql_admin.result
  minimum_tls_version          = "1.2"
  tags                         = local.common_tags
}

# Banco SQL criado via AzAPI para configurar a oferta gratuita e a pausa ao atingir seu limite.
resource "azapi_resource" "database" {
  type      = "Microsoft.Sql/servers/databases@2023-08-01"
  name      = "default"
  parent_id = azurerm_mssql_server.database_server.id
  location  = azurerm_resource_group.data_rg.location

  retry = {
    error_message_regex = ["InternalServerError"]
    interval_seconds    = 10
    max_interval_seconds = 60
  }

  timeouts {
    create = "30m"
  }

  body = {
    sku = {
      name     = "GP_S_Gen5"
      tier     = "GeneralPurpose"
      family   = "Gen5"
      capacity = 2
    }

    properties = {
      createMode                       = "Default"
      maxSizeBytes                     = 34359738368
      requestedBackupStorageRedundancy = "Local"
      useFreeLimit                     = true
      freeLimitExhaustionBehavior      = "AutoPause"
    }
  }

  tags = local.common_tags
}

# Azure Data Factory para orquestrar pipelines e atividades de integração de dados.
resource "azurerm_data_factory" "adf" {
  name                = "adf${random_id.suffix.hex}"
  resource_group_name = azurerm_resource_group.data_rg.name
  location            = azurerm_resource_group.data_rg.location
  tags                = local.common_tags
}

# Storage Account independente usada pelo Azure Functions para estado e pacote de deploy.
# Não reutiliza a conta ADLS Gen2 do Data Lake.
resource "azurerm_storage_account" "function_storage" {
  name                     = "stetl${random_id.suffix.hex}"
  resource_group_name      = azurerm_resource_group.data_rg.name
  location                 = azurerm_resource_group.data_rg.location
  account_tier             = "Standard"
  account_replication_type = "LRS"
  tags                     = local.common_tags
}

# Container privado de blobs usado pelo Flex Consumption para o pacote de deploy da Function App.
resource "azurerm_storage_container" "function_deployment" {
  name                  = "function-deployment"
  storage_account_id    = azurerm_storage_account.function_storage.id
  container_access_type = "private"
}

# Plano Linux Flex Consumption que fornece a capacidade de execução da Function App ETL.
resource "azurerm_service_plan" "function_plan" {
  name                = "asp-etl-${random_id.suffix.hex}"
  resource_group_name = azurerm_resource_group.data_rg.name
  location            = azurerm_resource_group.data_rg.location
  os_type             = "Linux"
  sku_name            = "FC1"
  tags                = local.common_tags
}

# Function App ETL, configurada com o runtime indicado nas variáveis.
# As funções Bronze, Silver e Gold serão publicadas como código dentro desta app.
resource "azurerm_function_app_flex_consumption" "etl" {
  name                = "etl-${random_id.suffix.hex}"
  resource_group_name = azurerm_resource_group.data_rg.name
  location            = azurerm_resource_group.data_rg.location
  service_plan_id     = azurerm_service_plan.function_plan.id

  storage_container_type      = "blobContainer"
  storage_container_endpoint  = "${azurerm_storage_account.function_storage.primary_blob_endpoint}${azurerm_storage_container.function_deployment.name}"
  storage_authentication_type = "StorageAccountConnectionString"
  storage_access_key          = azurerm_storage_account.function_storage.primary_access_key

  runtime_name           = var.function_runtime_name
  runtime_version        = var.function_runtime_version
  maximum_instance_count = 10
  instance_memory_in_mb  = 2048
  tags                   = local.common_tags

  site_config {}
}
