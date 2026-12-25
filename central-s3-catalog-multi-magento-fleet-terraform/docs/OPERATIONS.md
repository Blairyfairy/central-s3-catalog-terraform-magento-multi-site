# Operations

## Store creation
Run the generator with the same seed to reproduce exactly the same names and themes. Commit the generated JSON. Terraform `for_each` then creates one isolated stack per key.

## Catalog updates
Upload a versioned manifest, CSV, and media to `catalog/`. Trigger ECS import tasks after validation. For production, add an S3 EventBridge notification -> Step Functions workflow that validates schema, imports to a canary store, then fans out with controlled concurrency.

## Failover tests
1. Stop one ECS task and confirm the ALB keeps serving.
2. Reboot the Aurora writer with failover and confirm Magento reconnects.
3. Force Redis failover and confirm sessions survive.
4. Disable one AZ's targets and verify traffic remains healthy.
5. Restore an EFS recovery point in a non-production account.

## Secrets
The sample stores DB credentials in Secrets Manager. Add rotation before production. Never commit Magento crypt keys, admin passwords, payment credentials, or customer data.
