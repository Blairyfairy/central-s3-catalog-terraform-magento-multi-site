output "catalog_bucket_name" { value = module.catalog.primary_bucket_name }
output "catalog_replica_buckets" { value = module.catalog.replica_bucket_names }
output "store_urls" { value = { for k, v in module.store : k => v.url } }
output "store_alb_dns" { value = { for k, v in module.store : k => v.alb_dns_name } }
