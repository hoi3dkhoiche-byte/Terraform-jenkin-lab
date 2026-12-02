mock_provider "aws" {
  mock_data "aws_ssm_parameter" {
    defaults = {
      insecure_value = "ami-0123456789abcdef0"
    }
  }
}

run "network_routes" {
  command = apply

  module {
    source = "./modules/network"
  }

  variables {
    name_prefix         = "nt548-test"
    availability_zone   = "ap-southeast-1a"
    vpc_cidr            = "10.10.0.0/16"
    public_subnet_cidr  = "10.10.1.0/24"
    private_subnet_cidr = "10.10.2.0/24"
  }

  assert {
    condition = (
      aws_subnet.public.vpc_id == aws_vpc.lab.id &&
      aws_subnet.private.vpc_id == aws_vpc.lab.id &&
      aws_default_security_group.lab.vpc_id == aws_vpc.lab.id &&
      length(aws_default_security_group.lab.ingress) == 0 &&
      length(aws_default_security_group.lab.egress) == 0
    )
    error_message = "Both subnets and the default security group must belong to the VPC. The default group must have no rules."
  }

  assert {
    condition = (
      aws_internet_gateway.lab.vpc_id == aws_vpc.lab.id &&
      aws_nat_gateway.lab.subnet_id == aws_subnet.public.id &&
      aws_nat_gateway.lab.allocation_id == aws_eip.nat.id &&
      aws_route_table_association.public.subnet_id == aws_subnet.public.id &&
      aws_route_table_association.public.route_table_id == aws_route_table.public.id &&
      aws_route.public_internet.route_table_id == aws_route_table.public.id &&
      aws_route.public_internet.gateway_id == aws_internet_gateway.lab.id &&
      aws_route.public_internet.destination_cidr_block == "0.0.0.0/0"
    )
    error_message = "The public subnet must route internet traffic through the internet gateway and host the NAT gateway."
  }

  assert {
    condition = (
      aws_route_table_association.private.subnet_id == aws_subnet.private.id &&
      aws_route_table_association.private.route_table_id == aws_route_table.private.id &&
      aws_route.private_internet.route_table_id == aws_route_table.private.id &&
      aws_route.private_internet.nat_gateway_id == aws_nat_gateway.lab.id &&
      aws_route.private_internet.destination_cidr_block == "0.0.0.0/0"
    )
    error_message = "The private subnet must route internet traffic through the NAT gateway."
  }
}

run "ssh_security_groups" {
  command = apply

  module {
    source = "./modules/security"
  }

  variables {
    name_prefix = "nt548-test"
    vpc_id      = "vpc-0123456789abcdef0"
    ssh_cidr    = "203.0.113.10/32"
  }

  assert {
    condition = (
      one(aws_security_group.public.ingress).protocol == "tcp" &&
      one(aws_security_group.public.ingress).from_port == 22 &&
      one(aws_security_group.public.ingress).to_port == 22 &&
      one(aws_security_group.public.ingress).cidr_blocks == tolist([var.ssh_cidr])
    )
    error_message = "The bastion must accept SSH from only the configured IPv4 address."
  }

  assert {
    condition = (
      one(aws_security_group.private.ingress).protocol == "tcp" &&
      one(aws_security_group.private.ingress).from_port == 22 &&
      one(aws_security_group.private.ingress).to_port == 22 &&
      one(aws_security_group.private.ingress).security_groups == toset([aws_security_group.public.id]) &&
      length(coalesce(one(aws_security_group.private.ingress).cidr_blocks, [])) == 0
    )
    error_message = "The private instance must accept SSH from only the bastion security group."
  }
}

run "reject_open_ssh" {
  command = plan

  module {
    source = "./modules/security"
  }

  variables {
    name_prefix = "nt548-test"
    vpc_id      = "vpc-0123456789abcdef0"
    ssh_cidr    = "0.0.0.0/0"
  }

  expect_failures = [var.ssh_cidr]
}

run "instance_placement" {
  command = apply

  module {
    source = "./modules/compute"
  }

  variables {
    name_prefix               = "nt548-test"
    key_name                  = "test-key"
    instance_type             = "t3.micro"
    public_subnet_id          = "subnet-0123456789abcdef0"
    private_subnet_id         = "subnet-0123456789abcdef1"
    public_security_group_id  = "sg-0123456789abcdef0"
    private_security_group_id = "sg-0123456789abcdef1"
  }

  assert {
    condition = (
      aws_instance.public.subnet_id == var.public_subnet_id &&
      aws_instance.public.associate_public_ip_address &&
      aws_instance.public.vpc_security_group_ids == toset([var.public_security_group_id]) &&
      aws_instance.private.subnet_id == var.private_subnet_id &&
      !aws_instance.private.associate_public_ip_address &&
      aws_instance.private.vpc_security_group_ids == toset([var.private_security_group_id])
    )
    error_message = "Each instance must use its own subnet and security group. Only the bastion is assigned a public IP."
  }
}
