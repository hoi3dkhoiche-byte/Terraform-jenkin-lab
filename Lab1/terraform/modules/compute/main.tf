variable "name_prefix" {
  type = string
}

variable "key_name" {
  type = string
}

variable "instance_type" {
  type = string
}

variable "public_subnet_id" {
  type = string
}

variable "private_subnet_id" {
  type = string
}

variable "public_security_group_id" {
  type = string
}

variable "private_security_group_id" {
  type = string
}

data "aws_ssm_parameter" "al2023_ami" {
  name            = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
  with_decryption = false
}

resource "aws_instance" "public" {
  #checkov:skip=CKV_AWS_88:The public bastion requires a public IPv4. Its inbound SSH source is one IPv4 /32.
  #checkov:skip=CKV_AWS_126:Basic EC2 monitoring is sufficient for the exercise.
  #checkov:skip=CKV_AWS_135:t3.micro is EBS-optimized by default. Let alternate types use their EC2 defaults.
  #checkov:skip=CKV2_AWS_41:The bastion forwards SSH and requires no AWS API permissions.
  ami                         = data.aws_ssm_parameter.al2023_ami.insecure_value
  instance_type               = var.instance_type
  key_name                    = var.key_name
  subnet_id                   = var.public_subnet_id
  associate_public_ip_address = true
  vpc_security_group_ids      = [var.public_security_group_id]

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
  }

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "${var.name_prefix}-public-ec2"
  }
}

resource "aws_instance" "private" {
  #checkov:skip=CKV_AWS_126:Basic EC2 monitoring is sufficient for the exercise.
  #checkov:skip=CKV_AWS_135:t3.micro is EBS-optimized by default. Let alternate types use their EC2 defaults.
  #checkov:skip=CKV2_AWS_41:The private instance exercises SSH and NAT without calling AWS APIs.
  ami                         = data.aws_ssm_parameter.al2023_ami.insecure_value
  instance_type               = var.instance_type
  key_name                    = var.key_name
  subnet_id                   = var.private_subnet_id
  associate_public_ip_address = false
  vpc_security_group_ids      = [var.private_security_group_id]

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  root_block_device {
    encrypted   = true
    volume_type = "gp3"
  }

  lifecycle {
    ignore_changes = [ami]
  }

  tags = {
    Name = "${var.name_prefix}-private-ec2"
  }
}

output "public_instance_id" {
  value = aws_instance.public.id
}

output "public_ip" {
  value = aws_instance.public.public_ip
}

output "private_instance_id" {
  value = aws_instance.private.id
}

output "private_ip" {
  value = aws_instance.private.private_ip
}
