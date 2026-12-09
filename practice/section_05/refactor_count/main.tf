provider "aws" {
  region = "us-east-1"
}

# resource "aws_instance" "server1" {
#   ami           = var.ami_id
#   instance_type = var.instance_type
# }
#
# resource "aws_instance" "server2" {
#   ami           = var.ami_id
#   instance_type = var.instance_type
# }

resource "aws_instance" "servers" {
  count         = 2
  ami           = var.ami_id
  instance_type = var.instance_type
}

moved {
  from = aws_instance.server1
  to   = aws_instance.servers[0]
}

moved {
  from = aws_instance.server2
  to   = aws_instance.servers[1]
}

