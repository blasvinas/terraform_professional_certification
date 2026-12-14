provider "aws" {
  profile = "production"
}

resource "aws_security_group" "sg" {
  name = "sg01"
}

