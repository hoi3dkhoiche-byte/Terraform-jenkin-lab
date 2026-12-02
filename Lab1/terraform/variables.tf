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

variable "ssh_cidr" {
  description = "Public IPv4 address of the operator, with a /32 mask."
  type        = string
  nullable    = false
}
