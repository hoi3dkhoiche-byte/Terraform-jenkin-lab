terraform {
  required_version = ">= 1.7.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_availability_zones" "available" {
  state = "available"

  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

module "network" {
  source = "./modules/network"

  name_prefix         = var.name_prefix
  availability_zone   = data.aws_availability_zones.available.names[0]
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidr  = var.public_subnet_cidr
  private_subnet_cidr = var.private_subnet_cidr
}

module "security" {
  source = "./modules/security"

  name_prefix = var.name_prefix
  vpc_id      = module.network.vpc_id
  ssh_cidr    = var.ssh_cidr
}

module "compute" {
  source = "./modules/compute"

  name_prefix               = var.name_prefix
  instance_type             = var.instance_type
  key_name                  = var.key_name
  public_subnet_id          = module.network.public_subnet_id
  private_subnet_id         = module.network.private_subnet_id
  public_security_group_id  = module.security.public_security_group_id
  private_security_group_id = module.security.private_security_group_id

  depends_on = [module.network]
}
