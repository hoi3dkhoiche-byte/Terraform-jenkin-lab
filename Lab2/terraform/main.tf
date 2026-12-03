terraform {
  required_version = ">= 1.10, < 2.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  backend "s3" {
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region
}

data "aws_availability_zones" "available" {
  # checkov:skip=CKV_AWS_394:The single-AZ lab selects an available standard AZ for the target AWS account and region.
  state = "available"

  filter {
    name   = "zone-type"
    values = ["availability-zone"]
  }
}

module "network" {
  source = "../../Lab1/terraform/modules/network"

  name_prefix         = var.name_prefix
  vpc_cidr            = var.vpc_cidr
  public_subnet_cidr  = var.public_subnet_cidr
  private_subnet_cidr = var.private_subnet_cidr
  availability_zone   = data.aws_availability_zones.available.names[0]
}

module "security" {
  source = "../../Lab1/terraform/modules/security"

  name_prefix = var.name_prefix
  vpc_id      = module.network.vpc_id
  ssh_cidr    = var.ssh_cidr
}

module "compute" {
  source = "../../Lab1/terraform/modules/compute"

  name_prefix               = var.name_prefix
  key_name                  = var.key_name
  instance_type             = var.instance_type
  public_subnet_id          = module.network.public_subnet_id
  private_subnet_id         = module.network.private_subnet_id
  public_security_group_id  = module.security.public_security_group_id
  private_security_group_id = module.security.private_security_group_id

  depends_on = [module.network]
}
