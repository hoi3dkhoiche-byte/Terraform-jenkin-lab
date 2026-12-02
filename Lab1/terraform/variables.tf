variable "aws_region" {
  description = "AWS region in which the lab runs."
  type        = string
  default     = "ap-southeast-1"
}

variable "name_prefix" {
  description = "Prefix for the lab resource names and tags."
  type        = string
  default     = "nt548-lab1"
}

variable "vpc_cidr" {
  description = "IPv4 CIDR for the lab VPC."
  type        = string
  default     = "10.10.0.0/16"
}

variable "public_subnet_cidr" {
  description = "IPv4 CIDR for the public subnet."
  type        = string
  default     = "10.10.1.0/24"
}

variable "private_subnet_cidr" {
  description = "IPv4 CIDR for the private subnet."
  type        = string
  default     = "10.10.2.0/24"
}

variable "key_name" {
  description = "Name of an existing EC2 key pair in the selected AWS region."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.key_name)) > 0
    error_message = "Provide the name of an existing EC2 key pair."
  }
}

variable "ssh_cidr" {
  description = "Public IPv4 address of the operator, with a /32 mask."
  type        = string
  nullable    = false
}

variable "instance_type" {
  description = "EC2 instance type for the x86_64 Amazon Linux 2023 AMI."
  type        = string
  default     = "t3.micro"
}
