locals {
  instances = csvdecode(file("${path.module}/servers.csv"))
}

resource "aws_instance" "server" {
  for_each      = { for row in local.instances : row.name => row }
  ami           = each.value.ami
  instance_type = each.value.type

  tags = {
    Name = each.value.name
  }
}
