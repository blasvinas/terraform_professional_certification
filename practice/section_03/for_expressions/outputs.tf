output "environments" {
  value = [for env in var.environments : lower(env)]
}
