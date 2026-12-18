provider "aws" {
  region = "us-east-1"
}
resource "aws_launch_template" "lt" {
  name          = var.lt_name
  instance_type = var.instance_type
  image_id      = var.ami_id
}

resource "aws_autoscaling_group" "asg" {
  name             = var.asg_name
  min_size         = 1
  desired_capacity = 2
  max_size         = 3
  launch_template {
    id      = aws_launch_template.lt.id
    version = "$Latest"
  }
  availability_zones = ["us-east-1a", "us-east-1b"]
}
