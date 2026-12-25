# Magento Fleet on AWS — Terraform

A reusable AWS reference architecture for deploying many independently branded Magento Open Source storefronts from one Terraform configuration while distributing a centrally managed product catalog through replicated S3 buckets.

## What this repository creates

- One shared VPC spanning three Availability Zones.
- Public Application Load Balancers and private ECS Fargate Magento/Nginx tasks.
- One isolated Aurora MySQL-compatible database cluster per storefront.
- One ElastiCache Redis replication group per storefront with two cache nodes across AZs (sessions and application cache).
- EFS-backed shared Magento media and generated content so tasks can fail over between AZs.
- A primary catalog S3 bucket with versioning, encryption, and cross-region replication.
- A deterministic store generator that creates names, domains, color palettes, typography choices, and storefront configuration from a seed.
- EventBridge-driven catalog synchronization tasks for each store.
- Route 53, ACM, WAF, CloudWatch alarms, Secrets Manager, and autoscaling hooks.

## Important design decisions

This is infrastructure scaffolding, not a pre-installed commercial Magento image. Magento Open Source must be built into the container in `docker/magento-nginx`, and your product data/images must be legally owned or licensed. Do not upload counterfeit listings, trademark-infringing assets, or customer secrets to the catalog bucket.

Each store gets an independent database and Redis replication group. This gives strong isolation but is expensive at scale. For a lower-cost fleet, switch to shared Aurora and shared Redis with separate databases/key prefixes after validating Magento extension compatibility.

## Architecture

```text
Catalog editor
    |
    v
Primary S3 catalog bucket (us-west-2)
    | CRR
    +--------------------+--------------------+
    v                    v                    v
Replica bucket       Replica bucket       Replica bucket
us-east-1            eu-west-1            ap-southeast-2
    |                    |                    |
    +--------- EventBridge scheduled sync ---+
                         |
                ECS one-off import tasks
                         |
              +----------+----------+
              |                     |
         Store A ECS             Store N ECS
       Nginx + Magento          Nginx + Magento
        /    |     \             /    |     \
      ALB   EFS   Redis x2     ALB   EFS   Redis x2
              \ Aurora Multi-AZ / 
```

## Quick start

1. Install Terraform >= 1.8, AWS CLI v2, Python 3.11+, Docker, and `jq`.
2. Copy `environments/dev/terraform.tfvars.example` to `terraform.tfvars`.
3. Generate repeatable stores:

```bash
python3 scripts/generate_stores.py --count 6 --seed blair-luxury-2026 --output stores/generated.auto.tfvars.json
```

4. Build and push your Magento image to ECR, then set `magento_image`.
5. Deploy:

```bash
cd environments/dev
terraform init
terraform plan
terraform apply
```

6. Upload products:

```bash
aws s3 sync ../../catalog/ s3://$(terraform output -raw catalog_bucket_name)/catalog/
```

## Catalog contract

`catalog/catalog.json` is the canonical manifest. Product media lives below `catalog/media/`. A store import command receives:

- `CATALOG_BUCKET`
- `CATALOG_PREFIX`
- `STORE_CODE`
- `THEME_JSON`

The starter sync command downloads the manifest and invokes Magento's import CLI. Customize `scripts/catalog_sync.sh` for your product schema or PIM.

## Production checklist

- Replace example domains and request/validate ACM certificates.
- Put Terraform state in an encrypted S3 backend with DynamoDB locking or Terraform Cloud.
- Build a hardened Magento image and scan it in CI.
- Enable AWS Backup for Aurora and EFS.
- Add GuardDuty, Security Hub, centralized CloudTrail, and organization SCPs.
- Load-test checkout, Redis failover, Aurora failover, and ECS task replacement.
- Set budgets before creating many stores.

See `docs/OPERATIONS.md` and `docs/COSTS.md`.
