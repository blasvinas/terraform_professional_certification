provider "aws" {
  region = "us-east-1"
}

module "server" {
  source        = "../modules/ec2"
  ami           = "ami-03131b864b200af53"
  instance_type = "t3.micro"
  instance_name = "server01"
}
