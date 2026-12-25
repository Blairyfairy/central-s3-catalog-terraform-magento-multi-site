provider "aws" { region = var.primary_region }

provider "aws" {
  alias  = "replica_1"
  region = length(var.replica_regions) > 0 ? var.replica_regions[0] : "us-east-1"
}
provider "aws" {
  alias  = "replica_2"
  region = length(var.replica_regions) > 1 ? var.replica_regions[1] : "eu-west-1"
}

data "aws_availability_zones" "available" { state = "available" }

locals {
  name = "${var.project}-${var.environment}"
  tags = { Project = var.project, Environment = var.environment, ManagedBy = "Terraform" }
}

module "network" {
  source             = "./modules/network"
  name               = local.name
  vpc_cidr           = var.vpc_cidr
  availability_zones = slice(data.aws_availability_zones.available.names, 0, 3)
  tags               = local.tags
}

module "catalog" {
  source          = "./modules/catalog"
  name            = local.name
  replica_regions = var.replica_regions
  tags            = local.tags
  providers = {
    aws           = aws
    aws.replica_1 = aws.replica_1
    aws.replica_2 = aws.replica_2
  }
}

module "store" {
  for_each = var.stores
  source   = "./modules/store"

  name                  = "${local.name}-${each.key}"
  store                  = each.value
  vpc_id                 = module.network.vpc_id
  public_subnet_ids      = module.network.public_subnet_ids
  private_app_subnet_ids = module.network.private_app_subnet_ids
  private_data_subnet_ids = module.network.private_data_subnet_ids
  catalog_bucket_name    = module.catalog.primary_bucket_name
  magento_image          = var.magento_image
  route53_zone_id        = var.route53_zone_id
  tags                   = merge(local.tags, { Store = each.key })
}
