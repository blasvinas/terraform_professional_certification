provider "aws" {
  region = "us-east-1"
}

resource "aws_s3_bucket" "s3" {
  bucket = "blas-tf-test-bucket"
}

data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "allow_account_access" {
  statement {
    principals {
      type        = "AWS"
      identifiers = [data.aws_caller_identity.current.account_id]
    }

    actions = [
      "s3:GetObject",
      "s3:ListBucket"
    ]

    resources = [
      aws_s3_bucket.s3.arn,
      "${aws_s3_bucket.s3.arn}/*"
    ]
  }
}

resource "aws_s3_bucket_policy" "allow_account_access" {
  bucket = aws_s3_bucket.s3.id
  policy = data.aws_iam_policy_document.allow_account_access.json
}
