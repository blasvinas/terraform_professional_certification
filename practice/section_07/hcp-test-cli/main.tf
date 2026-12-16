terraform {
  cloud {

    organization = "blas-org"

    workspaces {
      name = "test-cli"
    }
  }
}

resource "aws_security_group" "sg" {
  name = "sg01"
}
