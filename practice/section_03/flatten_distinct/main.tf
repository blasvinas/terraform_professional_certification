locals {
  servers = {
    server01 = ["web", "java"]
    server02 = ["java", "postgres"]
    server03 = ["java", "mysql"]
  }
}

output "result" {
  value = distinct(flatten([for value in local.servers : value]))
}
