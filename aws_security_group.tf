resource "aws_security_group" "tailscale_node" {
  name_prefix = "${var.name}-"
  description = "Outbound connectivity for the Tailscale node"
  vpc_id      = data.aws_subnet.selected.vpc_id

  ingress {
    description = "Allow SSH connectivity from home network"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["192.168.100.0/24"]
  }

  ingress {
    description = "Allow VPC traffic to the home subnet router"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = local.vpc_ipv4_cidrs
  }

  egress {
    description = "Allow package installation and Tailscale connectivity"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = var.name
  }
}
