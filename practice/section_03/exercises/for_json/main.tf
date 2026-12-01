locals {
  raw_json = jsondecode(file("${path.module}/infra.json"))
}

