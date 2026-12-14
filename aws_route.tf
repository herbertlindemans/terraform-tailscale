resource "aws_route" "home" {
  for_each = {
    for pair in setproduct(var.vpc_route_table_ids, var.home_ipv4_cidrs) :
    "${pair[0]}|${pair[1]}" => {
      route_table_id = pair[0]
      cidr           = pair[1]
    }
  }

  route_table_id         = each.value.route_table_id
  destination_cidr_block = each.value.cidr
  network_interface_id   = aws_instance.tailscale_node.primary_network_interface_id

  lifecycle {
    precondition {
      condition     = data.aws_route_table.selected[each.value.route_table_id].vpc_id == data.aws_vpc.selected.id
      error_message = "Every selected route table must belong to the subnet router's VPC."
    }
  }
}
