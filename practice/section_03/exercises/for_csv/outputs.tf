output "servers" {
  value = local.servers
}

output "prod_servers" {
  value = { for server in local.servers : server.hostname => "{ cpu = ${server.cpu}, ram_gb = ${server.ram_gb} }" if server.is_prod }
}

output "regions" {
  value = { for server in local.servers : server.hostname => split(";", server.regions) }
}
