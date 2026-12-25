variable "project" { type=string; default="magento-fleet" }
variable "environment" { type=string; default="dev" }
variable "primary_region" { type=string; default="us-west-2" }
variable "replica_regions" { type=list(string); default=["us-east-1","eu-west-1"] }
variable "magento_image" { type=string }
variable "route53_zone_id" { type=string; default=null }
variable "stores" { type=any }
