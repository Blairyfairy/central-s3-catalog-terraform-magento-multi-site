variable "project" { type = string; default = "magento-fleet" }
variable "environment" { type = string; default = "dev" }
variable "primary_region" { type = string; default = "us-west-2" }
variable "replica_regions" { type = list(string); default = ["us-east-1", "eu-west-1"] }
variable "vpc_cidr" { type = string; default = "10.42.0.0/16" }
variable "route53_zone_id" { type = string; default = null }
variable "magento_image" { type = string }
variable "stores" {
  type = map(object({
    name             = string
    domain           = string
    store_code       = string
    desired_count    = optional(number, 2)
    cpu              = optional(number, 1024)
    memory           = optional(number, 2048)
    db_instance_class = optional(string, "db.t4g.medium")
    cache_node_type  = optional(string, "cache.t4g.small")
    theme = object({
      primary   = string
      secondary = string
      accent    = string
      font       = string
      layout     = string
    })
  }))
}
