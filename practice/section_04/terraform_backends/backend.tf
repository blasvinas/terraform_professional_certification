terraform {
  backend "s3" {
    bucket       = "blas-terraform-backend"
    key          = "terraform.backend"
    region       = "us-east-1"
    use_lockfile = true
  }
}
