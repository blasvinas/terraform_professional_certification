resource "aws_instance" "server" {
  ami           = var.ami_id
  instance_type = var.environment == "development" || var.environment == "stage" ? "t3.micro" : "t3.large"
}
