variable "lt_name" {
  type        = string
  description = "Launch template name"
}

variable "instance_type" {
  type        = string
  description = "Launch template instance type"
}

variable "ami_id" {
  type        = string
  description = "launch template image id"
}

variable "asg_name" {
  type        = string
  description = "Autoscaling group name"
}
