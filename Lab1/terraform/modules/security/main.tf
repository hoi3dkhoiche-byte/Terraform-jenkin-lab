variable "name_prefix" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "ssh_cidr" {
  type     = string
  nullable = false

  validation {
    condition     = can(cidrnetmask(var.ssh_cidr)) && endswith(var.ssh_cidr, "/32")
    error_message = "ssh_cidr must be a single IPv4 address, such as 203.0.113.10/32."
  }
}

resource "aws_security_group" "public" {
  #checkov:skip=CKV_AWS_382:The bastion uses IPv4 egress for the networking exercise.
  #checkov:skip=CKV2_AWS_5:The compute module attaches this group to the bastion via the module output.
  name_prefix = "${var.name_prefix}-public-"
  description = "Public bastion EC2 security group"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from operator IPv4 address"
    protocol    = "tcp"
    from_port   = 22
    to_port     = 22
    cidr_blocks = [var.ssh_cidr]
  }

  egress {
    description = "Outbound IPv4 traffic and SSH to private EC2"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.name_prefix}-public-sg"
  }
}

resource "aws_security_group" "private" {
  #checkov:skip=CKV_AWS_382:The private instance exercises IPv4 Internet egress through NAT Gateway.
  #checkov:skip=CKV2_AWS_5:The compute module attaches this group to the private instance via the module output.
  name_prefix = "${var.name_prefix}-private-"
  description = "Private EC2 security group"
  vpc_id      = var.vpc_id

  ingress {
    description     = "SSH from the public bastion security group"
    protocol        = "tcp"
    from_port       = 22
    to_port         = 22
    security_groups = [aws_security_group.public.id]
  }

  egress {
    description = "Outbound IPv4 traffic via NAT Gateway"
    protocol    = "-1"
    from_port   = 0
    to_port     = 0
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.name_prefix}-private-sg"
  }
}

output "public_security_group_id" {
  value = aws_security_group.public.id
}

output "private_security_group_id" {
  value = aws_security_group.private.id
}
