provider "aws" {
  region = "us-east-1"
}

data "aws_subnets" "subnets" {
  filter {
    name   = "tag:Env"
    values = ["Test"]
  }
}

data "aws_subnet" "subnet" {
  id = data.aws_subnets.subnets.ids[0]
}
