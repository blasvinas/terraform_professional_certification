# output "raw_json" {
#   value = local.raw_json
# }
#
# output "services" {
#   value = [for service in local.raw_json.services : service.name]
# }
#
# output "public_services" {
#   value = [for service in local.raw_json.services : "${service.name}:${service.port}" if service.public]
# }
#
# output "map_services" {
#   value = { for service in local.raw_json.services : service.name => service.port }
# }
#
output "map_services" {
  value = flatten([for service in local.raw_json.services : [for tag in service.tags : "service = ${service.name}, tag = ${tag}"]])
}
