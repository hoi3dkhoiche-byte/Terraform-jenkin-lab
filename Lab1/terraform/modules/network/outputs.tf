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
