output "aws_region" {
  description = "AWS region containing the lab resources."
  value       = var.aws_region
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.network.vpc_id
}

output "default_security_group_id" {
  description = "Default security group ID for the lab VPC."
  value       = module.network.default_security_group_id
}

output "public_subnet_id" {
  description = "Public subnet ID."
  value       = module.network.public_subnet_id
}

output "private_subnet_id" {
  description = "Private subnet ID."
  value       = module.network.private_subnet_id
}

output "internet_gateway_id" {
  description = "Internet gateway ID for the VPC."
  value       = module.network.internet_gateway_id
}

output "nat_gateway_id" {
  description = "NAT gateway ID for the private subnet."
  value       = module.network.nat_gateway_id
}

output "public_route_table_id" {
  description = "Public route table ID."
  value       = module.network.public_route_table_id
}

output "private_route_table_id" {
  description = "Private route table ID."
  value       = module.network.private_route_table_id
}

output "public_security_group_id" {
  description = "Public EC2 security group ID."
  value       = module.security.public_security_group_id
}

output "private_security_group_id" {
  description = "Private EC2 security group ID."
  value       = module.security.private_security_group_id
}

output "ssh_cidr" {
  description = "Operator IPv4 CIDR permitted to reach the public EC2 host."
  value       = var.ssh_cidr
}

output "public_instance_id" {
  description = "Public EC2 instance ID."
  value       = module.compute.public_instance_id
}

output "public_ip" {
  description = "Public IPv4 address for the bastion."
  value       = module.compute.public_ip
}

output "private_instance_id" {
  description = "Private EC2 instance ID."
  value       = module.compute.private_instance_id
}

output "private_ip" {
  description = "Private IPv4 address for the private EC2 host."
  value       = module.compute.private_ip
}
