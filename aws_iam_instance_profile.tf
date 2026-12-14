resource "aws_iam_instance_profile" "tailscale_node" {
  name = "${var.name}-profile"
  role = aws_iam_role.tailscale_node.name
}
