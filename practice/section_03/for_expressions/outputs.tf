output "environments" {
  value = [for env in var.environments : lower(env)]
}

output "environments_index" {
  value = [for index, env in var.environments : "${index} = ${lower(env)}"]
}

output "environments_map" {
  value = { for env in var.environments : env => lower(env) }
}

output "non_prod_env" {
  value = [for env in var.environments : env if lower(env) != "production"]
}

output "instances" {
  value = { for k, v in var.instances : k => v }
}
