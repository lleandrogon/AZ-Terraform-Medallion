resource "random_id" "suffix" {
  byte_length = 4
}

resource "random_password" "sql_admin" {
  length = 32
  min_lower = 1
  min_upper = 1
  min_numeric = 1
  min_special = 1
}