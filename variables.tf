variable "aws_region" {
  description = "AWS region containing the subnet."
  type        = string
}

variable "subnet_id" {
  description = "Existing subnet in which to launch the instance."
  type        = string
}

variable "home_ipv4_cidrs" {
  description = "Non-overlapping home IPv4 network CIDRs advertised by the home subnet router."
  type        = set(string)

  validation {
    condition = length(var.home_ipv4_cidrs) > 0 && alltrue([
      for cidr in var.home_ipv4_cidrs :
      can(cidrnetmask(cidr)) && try(cidrhost(cidr, 0) == split("/", cidr)[0] && tonumber(split("/", cidr)[1]) > 0, false)
    ])
    error_message = "Provide at least one canonical IPv4 network CIDR; a default route is not allowed."
  }
}

variable "vpc_route_table_ids" {
  description = "Route tables for every VPC subnet that should reach the home networks, including the main route table if used."
  type        = set(string)

  validation {
    condition     = length(var.vpc_route_table_ids) > 0
    error_message = "Provide at least one VPC route table ID."
  }
}

variable "tailscale_auth_key_secret_arn" {
  description = "Full ARN of a Secrets Manager JSON secret containing the Tailscale auth key in the auth.key field."
  type        = string

  validation {
    condition     = can(regex("^arn:[a-z0-9-]+:secretsmanager:[a-z0-9-]+:[0-9]{12}:secret:[A-Za-z0-9/_+=.@-]+-[A-Za-z0-9]{6}$", var.tailscale_auth_key_secret_arn))
    error_message = "Provide the full ARN of a Secrets Manager secret, including its six-character suffix."
  }
}

variable "name" {
  description = "Prefix used for AWS resource names and tags."
  type        = string
  default     = "tailscale-node"
}

variable "hostname" {
  description = "Hostname shown for this device in the Tailscale admin console."
  type        = string
  default     = "tailscale-node"

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9-]{0,62}$", var.hostname))
    error_message = "The hostname must be 1-63 letters, numbers, or hyphens, and start with a letter or number."
  }
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t3.micro"
}
