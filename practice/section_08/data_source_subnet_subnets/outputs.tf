output "subnets" {
  value = data.aws_subnets.subnets.ids
}

output "subnet" {
  value = data.aws_subnet.subnet.*
}
