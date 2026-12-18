# This is the DynamoDB table the app reads from now. I load the rows straight from the sample CSV,
# so the table always has the same data as the file the app uses on my laptop.
locals {
  listings = csvdecode(file("${path.module}/../propertylite/rets_property_sample.csv"))
}

resource "aws_dynamodb_table" "properties" {
  name         = "${var.name}-properties"
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "L_ListingID"

  attribute {
    name = "L_ListingID"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }
}

resource "aws_dynamodb_table_item" "listing" {
  for_each   = { for row in local.listings : row.L_ListingID => row }
  table_name = aws_dynamodb_table.properties.name
  hash_key   = aws_dynamodb_table.properties.hash_key
  item       = jsonencode({ for k, v in each.value : k => { S = v } })
}

# Depth item: secrets management. The admin API key is only stored in Secrets Manager.
# The task definition just points to the secret, and ECS hands the real value to the app when it starts.
resource "random_password" "api_key" {
  length  = 32
  special = false
}

resource "aws_secretsmanager_secret" "api_key" {
  name                    = "${var.name}/api-key"
  description             = "Admin API key for PropertyLite's /admin/config endpoint"
  recovery_window_in_days = 0 # delete it right away on destroy so I can rebuild with the same name
}

resource "aws_secretsmanager_secret_version" "api_key" {
  secret_id     = aws_secretsmanager_secret.api_key.id
  secret_string = random_password.api_key.result
}
