provider "aws" {
  region = "us-east-1"
}
resource "aws_launch_template" "name" {
  name          = var.lt_name
  instance_type = var.instance_type
  image_id      = var.ami_id
}
