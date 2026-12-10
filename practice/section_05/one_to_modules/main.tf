provider "aws" {
  region = "us-east-1"
}

# resource "aws_iam_user" "user" {
#   name = "user01"
# }
#
# resource "aws_security_group" "sg" {
#   name = "sg01"
# }
#
module "user" {
  source    = "./modules/user/"
  user_name = "user01"
}

module "sg" {
  source  = "./modules/sg/"
  sg_name = "sg01"
}

moved {
  from = aws_iam_user.user
  to   = module.user.aws_iam_user.user
}

moved {
  from = aws_security_group.sg
  to   = module.sg.aws_security_group.sg
}
