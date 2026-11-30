variable "environments" {
  type        = list(string)
  description = "List of environments"
}

variable "instances" {
  type        = map(string)
  description = "Instance type for each environment"
}
