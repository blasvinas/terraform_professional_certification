# You can use env variables AWS_CONFIG_FILE and AWS_SHARED_CREDENTIALS_FILE instead

provider "aws" {
  shared_config_files      = ["/home/blas/aws_config/config"]
  shared_credentials_files = ["/home/blas/aws_config/credentials"]
}

resource "aws_security_group" "sg" {
  name = "sg01"
}
