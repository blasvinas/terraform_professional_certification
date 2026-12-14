provider "aws" {
  profile = "terraform"
  assume_role {
    role_arn     = "arn:aws:iam::155569052071:role/admin_role"
    session_name = "terraform"
  }
}

resource "aws_security_group" "sg01" {
  name = "sg01"
}
