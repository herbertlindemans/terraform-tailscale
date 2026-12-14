# terraform-tailscale

## IPv4 site-to-site subnet routers

This example launches an Amazon Linux 2023 EC2 instance in an existing subnet
and configures it as a Tailscale subnet router. Together with a Linux subnet
router at home, it connects the two networks without installing Tailscale on
each device:

```text
Home devices <-> UniFi gateway <-> home Linux router
    <--- encrypted Tailscale tunnel --->
AWS Linux router <-> VPC route tables <-> VPC resources
```

Both routers disable subnet-route SNAT, so endpoints see the original source
address. This is IPv4 only, uses one router per site, and does not change the
default internet route.

Before applying:

1. Create a Tailscale auth key. An ephemeral, tagged key is recommended.
2. Store the key in AWS Secrets Manager as a JSON secret with a string field
   named `auth.key`, in the same account and region, using the default
   `aws/secretsmanager` KMS key. Create the secret outside Terraform so its
   value is not stored in Terraform state. Copy its full ARN, including the
   six-character suffix.
3. Ensure the subnet has outbound internet access (directly or through NAT),
   including access to the Secrets Manager endpoint. Your AWS identity needs
   permissions to read VPC configuration and create EC2, IAM, security-group
   and route resources.
4. Ensure home CIDRs do not overlap any VPC CIDR or other relevant tailnet
   route. Select the effective route tables for every VPC subnet that should
   reach home, including the main route table if used implicitly. Avoid
   conflicting existing routes. Do not mix the standalone `aws_route` resources
   in this configuration with inline `route` blocks managing the same tables.

Create `terraform.tfvars`, replacing all example values:

```hcl
aws_region                    = "us-east-1"
subnet_id                     = "subnet-0123456789abcdef0"
tailscale_auth_key_secret_arn = "arn:aws:secretsmanager:us-east-1:123456789012:secret:tailscale/auth-key-AbCdEf"
home_ipv4_cidrs               = ["192.168.100.0/24"]
vpc_route_table_ids           = ["rtb-0123456789abcdef0", "rtb-0123456789abcdef1"]
```

Then run:

```sh
terraform init
terraform plan
terraform apply
terraform output vpc_ipv4_cidrs
```

Review the plan: changing user data **replaces the instance**. Terraform
advertises the VPC's primary and associated IPv4 CIDRs, disables EC2
source/destination checking, enables IPv4 forwarding, and adds a route for
each home CIDR to each selected VPC route table. Adding VPC subnets may require
updating the route table list. The instance security group permits traffic
from the VPC CIDRs to the router. A boot-time systemd service also installs
policy rules that prefer the main routing table for the VPC CIDRs over
overlapping Tailscale routes.

AWS resource security groups, network ACLs and host firewalls must separately
allow the desired traffic from the actual home CIDRs and corresponding return
traffic. Router security-group rules and route tables do not grant access to
other AWS resources.

At first boot the instance installs Tailscale and reads the key using its
instance role; the secret value is not embedded in Terraform configuration,
state, or EC2 user data. Check `/var/log/cloud-init-output.log` if installation
or enrollment fails. The example grants unrestricted outbound traffic so
Tailscale can use direct UDP connections or HTTPS relays. The security group
also permits SSH from `192.168.100.0/24`. The instance role has the AWS-managed
`AmazonSSMManagedInstanceCore` policy, enabling Session Manager when the
instance can reach the Systems Manager endpoints.

If upgrading from the SSM Parameter Store configuration, replace
`tailscale_auth_key_parameter_name` with `tailscale_auth_key_secret_arn` in
your variables file. The user data change replaces the instance; ensure the
stored auth key is valid for enrolling the replacement. Rotating the secret
does not automatically re-enroll an existing instance.

## Home Linux router

Use an always-on Linux machine on the home LAN with a stable LAN IP or DHCP
reservation. The examples below use home CIDR `192.168.100.0/24` and router IP
`192.168.100.10`; replace these with your actual values. The native
[Synology Tailscale app](https://tailscale.com/docs/integrations/synology#limitations-and-known-issues)
cannot accept subnet routes; use a Linux VM or separate Linux machine instead.

1. Install Tailscale using the [Linux installation guide](https://tailscale.com/docs/install/linux).
2. Enable IPv4 forwarding persistently:

   ```sh
   echo 'net.ipv4.ip_forward = 1' | sudo tee /etc/sysctl.d/99-tailscale-forwarding.conf
   sudo sysctl -p /etc/sysctl.d/99-tailscale-forwarding.conf
   ```

3. Join the same tailnet and advertise the home CIDRs. For a new node:

   ```sh
   sudo tailscale up --advertise-routes=192.168.100.0/24 --accept-routes --snat-subnet-routes=false
   ```

   Follow the authentication prompt. For an already-enrolled node, use
   `tailscale set` with the same three flags. Use a comma-separated list for
   multiple CIDRs, matching `home_ipv4_cidrs`; the router must be able to reach
   all of them. `--accept-routes` accepts other approved routes, so restrict
   access through your tailnet policy.

   If an accepted Tailscale route sends traffic for a local home CIDR back into
   Tailscale, prefer the main routing table for that CIDR. First confirm that
   the main table has the correct LAN route and that priority `2500` is
   available:

   ```sh
   ip -4 route show table main
   ip -4 rule show priority 2500
   sudo ip -4 rule add to 192.168.100.0/24 priority 2500 lookup main
   ip -4 route get 192.168.100.11
   ```

   Replace the example CIDR and test address. The rule is temporary. For a
   home router using systemd, install the following service once, replacing
   the example CIDR in both places:

   ```sh
   sudo tee /etc/systemd/system/tailscale-home-route.service >/dev/null <<'EOF'
   [Unit]
   Description=Prefer the home LAN route over Tailscale
   Before=tailscaled.service

   [Service]
   Type=oneshot
   ExecStart=/bin/sh -c 'ip -4 rule show priority 2500 | grep -Fq "to 192.168.100.0/24 lookup main" || ip -4 rule add to 192.168.100.0/24 priority 2500 lookup main'
   RemainAfterExit=yes

   [Install]
   WantedBy=multi-user.target
   EOF
   sudo systemctl daemon-reload
   sudo systemctl enable --now tailscale-home-route.service
   ```

   The service preserves the rule across reboots. For additional home CIDRs,
   configure a rule for each. See
   [Tailscale's LAN routing guidance](https://tailscale.com/docs/reference/troubleshooting/network-configuration/lan-traffic-overlapping-subnets).
   EC2 user data cannot configure the home router.
4. Clamp TCP MSS as recommended by Tailscale. Run this on the home router and
   add the equivalent rule to its persistent firewall configuration so it
   survives reboots. Allow forwarding between the home and VPC CIDRs over
   `tailscale0` in both directions in the home router's firewall.

   ```sh
   sudo iptables -t mangle -C FORWARD -o tailscale0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu ||
     sudo iptables -t mangle -A FORWARD -o tailscale0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --clamp-mss-to-pmtu
   ```

## UniFi and Tailscale configuration

1. Add a UniFi gateway static IPv4 route for **each** VPC CIDR printed by
   `terraform output vpc_ipv4_cidrs`, with the home router's stable LAN IP as
   next hop (`192.168.100.10` in the example). The next hop must be reachable
   on a directly connected gateway network. Allow the desired traffic in the
   UniFi firewall, including between VLANs as appropriate, without masquerading
   these site-to-site flows. Do not replace the default internet route. Devices
   using another gateway need equivalent routes there.
2. In the [Tailscale Machines page](https://login.tailscale.com/admin/machines),
   approve the VPC CIDRs advertised by AWS and the home CIDRs advertised by the
   home router, unless auto-approvers already authorize them.
3. In the [Tailscale access policy](https://login.tailscale.com/admin/acls/file),
   allow the required traffic between home and VPC CIDRs in both directions.
   Merge these example grants into your existing policy, replacing the CIDRs
   and limiting protocols and ports as needed:

   ```json
   "grants": [
     { "src": ["192.168.100.0/24"], "dst": ["10.10.0.0/16"], "ip": ["*"] },
     { "src": ["10.10.0.0/16"], "dst": ["192.168.100.0/24"], "ip": ["*"] }
   ]
   ```

   Include every relevant CIDR. Route approval and access grants are separate.

## Verify

- Check `tailscale status` and `ip route show table all` on both routers and
  confirm that peer subnet routes are approved and accepted.
- From a home device without Tailscale, connect to a permitted service on an AWS
  private IP; test a permitted home service from an AWS resource as well. If
  using ping, remember ICMP may be blocked.
- If traffic fails, check VPC route tables, UniFi routes and firewall, AWS
  security groups and network ACLs, Linux forwarding/firewall rules, and
  Tailscale grants.

See Tailscale's [site-to-site guide](https://tailscale.com/docs/features/site-to-site)
and [AWS subnet-router guide](https://tailscale.com/docs/install/cloud/aws).