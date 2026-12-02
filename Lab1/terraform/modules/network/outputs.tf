output "vpc_id" {
  value = aws_vpc.lab.id
}

output "default_security_group_id" {
  value = aws_default_security_group.lab.id
}

output "public_subnet_id" {
  value = aws_subnet.public.id
}

output "private_subnet_id" {
  value = aws_subnet.private.id
}

output "internet_gateway_id" {
  value = aws_internet_gateway.lab.id
}

output "nat_gateway_id" {
  value = aws_nat_gateway.lab.id
}

output "public_route_table_id" {
  value = aws_route_table.public.id
}

output "private_route_table_id" {
  value = aws_route_table.private.id
}
