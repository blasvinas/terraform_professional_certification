output "ip" {
  value = aws_eip.ip.public_ip
}

output "public_ip" {
  value = data.terraform_remote_state.s3.outputs.ip
}
