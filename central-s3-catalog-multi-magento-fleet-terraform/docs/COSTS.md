# Cost notes

This architecture favors isolation and availability over minimum cost. Every store creates two Aurora instances, two Redis nodes, an ALB, ECS tasks, and EFS. A large fleet can cost thousands of dollars per month before traffic.

Cost-reduction modes to add:
- shared Aurora cluster with one schema per store;
- shared Redis cluster with unique prefixes;
- shared ALB with host-based routing;
- one ECS cluster for all services;
- two NAT gateways instead of three in non-production;
- Fargate Spot for catalog import workers;
- CloudFront in front of ALBs and S3 media.

Set AWS Budgets and cost-allocation tags before deploying.
