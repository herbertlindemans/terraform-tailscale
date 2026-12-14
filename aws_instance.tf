resource "aws_instance" "tailscale_node" {
  ami                    = data.aws_ssm_parameter.amazon_linux_2023_ami.value
  instance_type          = var.instance_type
  subnet_id              = var.subnet_id
  vpc_security_group_ids = [aws_security_group.tailscale_node.id]
  iam_instance_profile   = aws_iam_instance_profile.tailscale_node.name
  source_dest_check      = false

  user_data = templatefile("${path.module}/user_data.sh.tftpl", {
    auth_key_secret_arn = var.tailscale_auth_key_secret_arn
    hostname            = var.hostname
    region              = data.aws_region.current.name
    vpc_routes          = join(",", local.vpc_ipv4_cidrs)
  })

  user_data_replace_on_change = true

  depends_on = [aws_iam_role_policy.read_auth_key]

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  tags = {
    Name = var.name
  }
}
