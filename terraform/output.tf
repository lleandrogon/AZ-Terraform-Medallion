output "resource_group_name" {
    value = azurerm_resource_group.data_rg.name
}

output "storage_gen2_name" {
    value = azurerm_storage_account.gen2.name
}

output "sql_server_name" {
    value = azurerm_mssql_server.database_server.name
}

output "function_url_name" {
    value = "https://${azurerm_function_app_flex_consumption.etl.name}.azurewebsites.net"
}