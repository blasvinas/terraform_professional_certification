provider "aws" {
  region = "us-east-1"
}

# resource "aws_instance" "server1" {
#   ami           = var.servers["server1"]["ami"]
#   instance_type = var.servers["server1"]["type"]
# }
#
# resource "aws_instance" "server2" {
#   ami           = var.servers["server2"]["ami"]
#   instance_type = var.servers["server2"]["type"]
# }
#
resource "aws_instance" "servers" {
  for_each      = var.servers
  ami           = each.value["ami"]
  instance_type = each.value["type"]
}

moved {
  from = aws_instance.server1
  to   = aws_instance.servers["server1"]
}

moved {
  from = aws_instance.server2
  to   = aws_instance.servers["server2"]
}
