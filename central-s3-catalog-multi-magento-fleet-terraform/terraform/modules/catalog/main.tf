terraform { required_providers { aws = { source = "hashicorp/aws"; configuration_aliases = [aws.replica_1, aws.replica_2] } } }
variable "name" { type = string }
variable "replica_regions" { type = list(string) }
variable "tags" { type = map(string) }

data "aws_caller_identity" "current" {}
resource "aws_kms_key" "primary" { description = "Catalog encryption"; enable_key_rotation = true; tags = var.tags }
resource "aws_s3_bucket" "primary" { bucket = "${var.name}-catalog-${data.aws_caller_identity.current.account_id}"; tags = var.tags }
resource "aws_s3_bucket_versioning" "primary" { bucket = aws_s3_bucket.primary.id; versioning_configuration { status = "Enabled" } }
resource "aws_s3_bucket_server_side_encryption_configuration" "primary" {
  bucket = aws_s3_bucket.primary.id
  rule { apply_server_side_encryption_by_default { sse_algorithm = "aws:kms"; kms_master_key_id = aws_kms_key.primary.arn } }
}
resource "aws_s3_bucket_public_access_block" "primary" { bucket = aws_s3_bucket.primary.id; block_public_acls = true; block_public_policy = true; ignore_public_acls = true; restrict_public_buckets = true }

resource "aws_s3_bucket" "replica_1" { provider = aws.replica_1; count = length(var.replica_regions) > 0 ? 1 : 0; bucket = "${var.name}-catalog-r1-${data.aws_caller_identity.current.account_id}"; tags = var.tags }
resource "aws_s3_bucket_versioning" "replica_1" { provider = aws.replica_1; count = length(var.replica_regions) > 0 ? 1 : 0; bucket = aws_s3_bucket.replica_1[0].id; versioning_configuration { status = "Enabled" } }
resource "aws_s3_bucket" "replica_2" { provider = aws.replica_2; count = length(var.replica_regions) > 1 ? 1 : 0; bucket = "${var.name}-catalog-r2-${data.aws_caller_identity.current.account_id}"; tags = var.tags }
resource "aws_s3_bucket_versioning" "replica_2" { provider = aws.replica_2; count = length(var.replica_regions) > 1 ? 1 : 0; bucket = aws_s3_bucket.replica_2[0].id; versioning_configuration { status = "Enabled" } }

resource "aws_iam_role" "replication" { name = "${var.name}-s3-replication"; assume_role_policy = jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Principal={Service="s3.amazonaws.com"},Action="sts:AssumeRole"}]}); tags = var.tags }
resource "aws_iam_role_policy" "replication" {
  role = aws_iam_role.replication.id
  policy = jsonencode({Version="2012-10-17",Statement=[
    {Effect="Allow",Action=["s3:GetReplicationConfiguration","s3:ListBucket"],Resource=[aws_s3_bucket.primary.arn]},
    {Effect="Allow",Action=["s3:GetObjectVersionForReplication","s3:GetObjectVersionAcl","s3:GetObjectVersionTagging"],Resource=["${aws_s3_bucket.primary.arn}/*"]},
    {Effect="Allow",Action=["s3:ReplicateObject","s3:ReplicateDelete","s3:ReplicateTags"],Resource=concat(length(var.replica_regions)>0?["${aws_s3_bucket.replica_1[0].arn}/*"]:[],length(var.replica_regions)>1?["${aws_s3_bucket.replica_2[0].arn}/*"]:[])}
  ]})
}
resource "aws_s3_bucket_replication_configuration" "primary" {
  count      = length(var.replica_regions) > 0 ? 1 : 0
  depends_on = [aws_s3_bucket_versioning.primary, aws_s3_bucket_versioning.replica_1, aws_s3_bucket_versioning.replica_2]
  role       = aws_iam_role.replication.arn
  bucket     = aws_s3_bucket.primary.id
  dynamic "rule" {
    for_each = length(var.replica_regions) > 0 ? [1] : []
    content { id = "replica-1"; status = "Enabled"; destination { bucket = aws_s3_bucket.replica_1[0].arn; storage_class = "STANDARD" } }
  }
  dynamic "rule" {
    for_each = length(var.replica_regions) > 1 ? [1] : []
    content { id = "replica-2"; status = "Enabled"; destination { bucket = aws_s3_bucket.replica_2[0].arn; storage_class = "STANDARD" } }
  }
}
output "primary_bucket_name" { value = aws_s3_bucket.primary.id }
output "replica_bucket_names" { value = concat(aws_s3_bucket.replica_1[*].id, aws_s3_bucket.replica_2[*].id) }
