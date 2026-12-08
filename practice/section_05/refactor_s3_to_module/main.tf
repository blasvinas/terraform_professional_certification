# resource "aws_s3_bucket" "my_bucket" {
# bucket = "blas-bucket-1234"
# }

module "s3" {
  source      = "../modules/s3"
  bucket_name = "blas-bucket-1234"
}

moved {
  from = aws_s3_bucket.my_bucket
  to   = module.s3.aws_s3_bucket.my_bucket
}
