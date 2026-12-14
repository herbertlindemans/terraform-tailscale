resource "aws_iam_role_policy_attachment" "session_manager" {
  role       = aws_iam_role.tailscale_node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}
