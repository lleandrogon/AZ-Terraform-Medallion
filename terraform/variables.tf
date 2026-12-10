variable "environment" {
  type        = list(string)
  description = "Tipo de ambiente"
  default     = ["prod", "dev"]
}

variable "allowed_locations" {
  type        = list(string)
  description = "Lista de localidades permitidas"
  default     = ["Central US", "South Central US", "Canada Central"]
}

variable "data_lake_folders" {
  type        = set(string)
  description = "Diretórios criados dentro do filesystem medallion"
  default     = ["transient", "bronze", "silver", "gold"]
}

variable "sql_admin_login" {
  type        = string
  description = "Login administrador do servidor Azure SQL; não use nomes reservados como admin"
  default     = "sqlmedallionadmin"
}

variable "function_runtime_name" {
  type        = string
  description = "Runtime usado pela Azure Function ETL"
  default     = "python"
}

variable "function_runtime_version" {
  type        = string
  description = "Versão do runtime usado pela Azure Function ETL"
  default     = "3.11"
}


