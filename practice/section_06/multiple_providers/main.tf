provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  alias  = "east"
  region = "us-east-2"
}

provider "aws" {
  alias  = "west"
  region = "us-west-1"
}

resource "aws_security_group" "sg_east" {
  name     = "sg_east"
  provider = aws.east
}

resource "aws_security_group" "sg_west" {
  name     = "sg_west"
  provider = aws.west
}
