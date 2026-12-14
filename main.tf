terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_region" "current" {}

data "aws_subnet" "selected" {
  id = var.subnet_id
}

data "aws_vpc" "selected" {
  id = data.aws_subnet.selected.vpc_id
}

data "aws_route_table" "selected" {
  for_each       = var.vpc_route_table_ids
  route_table_id = each.value
}

data "aws_ssm_parameter" "amazon_linux_2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

locals {
  vpc_ipv4_cidrs = sort(distinct(concat(
    [data.aws_vpc.selected.cidr_block],
    [for association in data.aws_vpc.selected.cidr_block_associations : association.cidr_block if association.state == "associated"]
  )))
}
