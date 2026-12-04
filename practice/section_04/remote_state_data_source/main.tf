data "terraform_remote_state" "s3" {
  backend = "s3"
  config = {
    bucket = "blas-terraform-backend"
    key    = "terraform.backend"
    region = "us-east-1"
  }
}


resource "aws_eip" "ip" {
  domain = "vpc"
}
