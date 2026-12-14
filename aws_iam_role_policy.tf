resource "aws_iam_role_policy" "read_auth_key" {
  name = "${var.name}-read-auth-key"
  role = aws_iam_role.tailscale_node.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = var.tailscale_auth_key_secret_arn
    }]
  })
}
