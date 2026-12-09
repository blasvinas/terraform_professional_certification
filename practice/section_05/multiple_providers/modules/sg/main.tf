resource "aws_security_group" "sg_dev" {
  name     = var.dev_sg_name
  provider = aws.dev
}

resource "aws_security_group" "sg_prod" {
  name     = var.prod_sg_name
  provider = aws.prod
}
