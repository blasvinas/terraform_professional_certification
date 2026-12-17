provider "aws" {
  region = "us-east-1"
}

resource "aws_iam_user" "user" {
  name = var.user_name
}

resource "aws_iam_user_login_profile" "psw" {
  user                    = aws_iam_user.user.name
  password_reset_required = true
}

resource "aws_iam_access_key" "key" {
  user = aws_iam_user.user.name
}
