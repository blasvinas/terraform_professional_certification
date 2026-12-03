terraform {
  required_version = "1.15.9"

  required_providers {
    aws = {
      version = "6.74.0"
      source  = "hashicorp/aws"
    }
    time = {
      source  = "hashicorp/time"
      version = "0.14.2"
    }
  }
}
