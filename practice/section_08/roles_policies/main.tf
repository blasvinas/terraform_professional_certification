# Creating a policy using jsonenconde
resource "aws_iam_policy" "policy1" {
  name = "test-policy1"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ec2:Describe"]
        Resource = "*"
      }
    ]
  })
}

# Creaing a policy using a policy document 
data "aws_iam_policy_document" "policy2" {
  statement {
    actions   = ["ec2:Describe"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "policy2" {
  name   = "test-policy2"
  policy = data.aws_iam_policy_document.policy2.json
}

# Crete a user
resource "aws_iam_user" "user01" {
  name = "user01"
}

# Attach policy to a user 
resource "aws_iam_user_policy_attachment" "policy" {
  user       = aws_iam_user.user01.name
  policy_arn = aws_iam_policy.policy1.arn
}

# Create a role 
resource "aws_iam_role" "role1" {
  name = "test-role-01"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "sts:AssumeRole"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

# Attaching policy to a role 
resource "aws_iam_role_policy_attachment" "policy" {
  role       = aws_iam_role.role1.name
  policy_arn = aws_iam_policy.policy1.arn
}
