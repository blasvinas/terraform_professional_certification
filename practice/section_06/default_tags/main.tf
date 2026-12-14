provider "aws" {
  region = "us-east-1"
  default_tags {
    tags = {
      Team = "Linux"
      Env  = "Dev"
    }
  }
}

resource "aws_security_group" "sg01" {
  name = "sg01"
}

resource "aws_security_group" "sg02" {
  name = "sg02"

  tags = {
    Env = "Prod"
  }
}
