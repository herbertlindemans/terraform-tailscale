output "vpc_ipv4_cidrs" {
  description = "VPC IPv4 CIDRs advertised by the Tailscale router."
  value       = local.vpc_ipv4_cidrs
}
