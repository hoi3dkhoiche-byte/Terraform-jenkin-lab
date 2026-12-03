variable "aws_region" {
  description = "AWS region for the lab infrastructure."
  type        = string
  default     = "ap-southeast-1"
}

variable "name_prefix" {
  description = "Prefix used for the Names of the provisioned resources."
  type        = string
  default     = "nt548-lab2-tf"
}

variable "vpc_cidr" {
  description = "IPv4 CIDR block for the VPC."
  type        = string
  default     = "10.10.0.0/16"
}

variable "public_subnet_cidr" {
  description = "IPv4 CIDR block for the public subnet."
  type        = string
  default     = "10.10.1.0/24"
}

variable "private_subnet_cidr" {
  description = "IPv4 CIDR block for the private subnet."
  type        = string
  default     = "10.10.2.0/24"
}

variable "ssh_cidr" {
  description = "Operator's public IPv4 address with a /32 suffix."
  type        = string
  nullable    = false

  validation {
    condition     = can(cidrnetmask(var.ssh_cidr)) && endswith(var.ssh_cidr, "/32")
    error_message = "ssh_cidr must be a single IPv4 address in /32 CIDR notation."
  }
}

variable "key_name" {
  description = "Name of an existing EC2 key pair in aws_region."
  type        = string
  nullable    = false

  validation {
    condition     = length(trimspace(var.key_name)) > 0
    error_message = "key_name must name an existing EC2 key pair."
  }
}

variable "instance_type" {
  description = "x86_64 EC2 instance type for both hosts."
  type        = string
  default     = "t3.micro"
}
