locals {
  servers = csvdecode(file("${path.module}/servers.csv"))
}
