run "valid_s3_name" {
  command = plan

  assert {
    condition     = length(aws_s3_bucket.my_bucket.bucket) > 3
    error_message = "The bucket name must be greater than 3 characters"
  }
}
