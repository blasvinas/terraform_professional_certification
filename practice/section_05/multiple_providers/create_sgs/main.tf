provider "aws" {
  region = "us-east-1"
}

provider "aws" {
  region = "us-west-1"
  alias  = "dev"
}

provider "aws" {
  region = "us-west-2"
  alias  = "prod"
}

module "sg" {
  source       = "../modules/sg/"
  dev_sg_name  = "sg_dev"
  prod_sg_name = "sg_prod"
  providers = {
    aws.dev  = aws.dev
    aws.prod = aws.prod
  }
}
