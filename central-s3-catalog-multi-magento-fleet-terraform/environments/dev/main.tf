module "fleet" {
  source          = "../../terraform"
  project         = var.project
  environment     = var.environment
  primary_region  = var.primary_region
  replica_regions = var.replica_regions
  magento_image   = var.magento_image
  route53_zone_id = var.route53_zone_id
  stores           = var.stores
}
output "catalog_bucket_name" { value = module.fleet.catalog_bucket_name }
output "store_urls" { value = module.fleet.store_urls }
