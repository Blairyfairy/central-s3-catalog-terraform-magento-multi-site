variable "name" { type = string }
variable "store" { type = any }
variable "vpc_id" { type = string }
variable "public_subnet_ids" { type = list(string) }
variable "private_app_subnet_ids" { type = list(string) }
variable "private_data_subnet_ids" { type = list(string) }
variable "catalog_bucket_name" { type = string }
variable "magento_image" { type = string }
variable "route53_zone_id" { type = string; default = null }
variable "tags" { type = map(string) }

data "aws_region" "current" {}
resource "random_password" "db" { length = 32; special = true; override_special = "!#$%&*()-_=+[]{}<>:?" }
resource "aws_secretsmanager_secret" "db" { name = "${var.name}/database"; tags = var.tags }
resource "aws_secretsmanager_secret_version" "db" { secret_id = aws_secretsmanager_secret.db.id; secret_string = jsonencode({username="magento",password=random_password.db.result}) }

resource "aws_security_group" "alb" { name = "${var.name}-alb"; vpc_id = var.vpc_id; ingress { from_port=80; to_port=80; protocol="tcp"; cidr_blocks=["0.0.0.0/0"] }; ingress { from_port=443; to_port=443; protocol="tcp"; cidr_blocks=["0.0.0.0/0"] }; egress { from_port=0; to_port=0; protocol="-1"; cidr_blocks=["0.0.0.0/0"] }; tags=var.tags }
resource "aws_security_group" "app" { name = "${var.name}-app"; vpc_id = var.vpc_id; ingress { from_port=8080; to_port=8080; protocol="tcp"; security_groups=[aws_security_group.alb.id] }; egress { from_port=0; to_port=0; protocol="-1"; cidr_blocks=["0.0.0.0/0"] }; tags=var.tags }
resource "aws_security_group" "data" { name = "${var.name}-data"; vpc_id=var.vpc_id; ingress { from_port=3306; to_port=3306; protocol="tcp"; security_groups=[aws_security_group.app.id] }; ingress { from_port=6379; to_port=6379; protocol="tcp"; security_groups=[aws_security_group.app.id] }; ingress { from_port=2049; to_port=2049; protocol="tcp"; security_groups=[aws_security_group.app.id] }; tags=var.tags }

resource "aws_db_subnet_group" "this" { name = var.name; subnet_ids=var.private_data_subnet_ids; tags=var.tags }
resource "aws_rds_cluster" "this" {
  cluster_identifier = var.name
  engine = "aurora-mysql"
  engine_mode = "provisioned"
  database_name = "magento"
  master_username = "magento"
  master_password = random_password.db.result
  db_subnet_group_name = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.data.id]
  backup_retention_period = 7
  preferred_backup_window = "07:00-09:00"
  storage_encrypted = true
  deletion_protection = true
  skip_final_snapshot = false
  final_snapshot_identifier = "${var.name}-final"
  tags=var.tags
}
resource "aws_rds_cluster_instance" "this" { count=2; identifier="${var.name}-${count.index+1}"; cluster_identifier=aws_rds_cluster.this.id; instance_class=var.store.db_instance_class; engine=aws_rds_cluster.this.engine; db_subnet_group_name=aws_db_subnet_group.this.name; publicly_accessible=false; tags=var.tags }

resource "aws_elasticache_subnet_group" "this" { name=var.name; subnet_ids=var.private_data_subnet_ids }
resource "aws_elasticache_replication_group" "this" {
  replication_group_id = substr(replace(var.name,"_","-"),0,40)
  description = "Magento cache and sessions"
  node_type = var.store.cache_node_type
  port = 6379
  parameter_group_name = "default.redis7"
  num_cache_clusters = 2
  automatic_failover_enabled = true
  multi_az_enabled = true
  subnet_group_name = aws_elasticache_subnet_group.this.name
  security_group_ids = [aws_security_group.data.id]
  at_rest_encryption_enabled = true
  transit_encryption_enabled = true
  snapshot_retention_limit = 7
  tags=var.tags
}
resource "aws_efs_file_system" "this" { encrypted=true; throughput_mode="elastic"; tags=merge(var.tags,{Name=var.name}) }
resource "aws_efs_mount_target" "this" { for_each=toset(var.private_app_subnet_ids); file_system_id=aws_efs_file_system.this.id; subnet_id=each.value; security_groups=[aws_security_group.data.id] }
resource "aws_efs_access_point" "media" { file_system_id=aws_efs_file_system.this.id; posix_user { uid=33; gid=33 }; root_directory { path="/magento"; creation_info { owner_uid=33; owner_gid=33; permissions="0775" } }; tags=var.tags }

resource "aws_ecs_cluster" "this" { name=var.name; setting { name="containerInsights"; value="enabled" }; tags=var.tags }
resource "aws_cloudwatch_log_group" "this" { name="/ecs/${var.name}"; retention_in_days=30; tags=var.tags }
resource "aws_iam_role" "execution" { name="${var.name}-exec"; assume_role_policy=jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Principal={Service="ecs-tasks.amazonaws.com"},Action="sts:AssumeRole"}]}); tags=var.tags }
resource "aws_iam_role_policy_attachment" "execution" { role=aws_iam_role.execution.name; policy_arn="arn:aws:iam::aws:policy/service-role/AmazonECSTaskExecutionRolePolicy" }
resource "aws_iam_role_policy" "execution_secrets" { role=aws_iam_role.execution.id; policy=jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Action=["secretsmanager:GetSecretValue"],Resource=[aws_secretsmanager_secret.db.arn]}]}) }
resource "aws_iam_role" "task" { name="${var.name}-task"; assume_role_policy=jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Principal={Service="ecs-tasks.amazonaws.com"},Action="sts:AssumeRole"}]}); tags=var.tags }
resource "aws_iam_role_policy" "task" { role=aws_iam_role.task.id; policy=jsonencode({Version="2012-10-17",Statement=[{Effect="Allow",Action=["s3:GetObject","s3:ListBucket"],Resource=["arn:aws:s3:::${var.catalog_bucket_name}","arn:aws:s3:::${var.catalog_bucket_name}/*"]}]}) }

resource "aws_ecs_task_definition" "this" {
  family=var.name; cpu=tostring(var.store.cpu); memory=tostring(var.store.memory); network_mode="awsvpc"; requires_compatibilities=["FARGATE"]
  execution_role_arn=aws_iam_role.execution.arn; task_role_arn=aws_iam_role.task.arn
  volume { name="magento-data"; efs_volume_configuration { file_system_id=aws_efs_file_system.this.id; transit_encryption="ENABLED"; authorization_config { access_point_id=aws_efs_access_point.media.id; iam="ENABLED" } } }
  container_definitions=jsonencode([{name="magento",image=var.magento_image,essential=true,portMappings=[{containerPort=8080,hostPort=8080,protocol="tcp"}],environment=[
    {name="STORE_NAME",value=var.store.name},{name="STORE_CODE",value=var.store.store_code},{name="BASE_URL",value="https://${var.store.domain}/"},{name="DB_HOST",value=aws_rds_cluster.this.endpoint},{name="REDIS_HOST",value=aws_elasticache_replication_group.this.primary_endpoint_address},{name="CATALOG_BUCKET",value=var.catalog_bucket_name},{name="CATALOG_PREFIX",value="catalog/"},{name="THEME_JSON",value=jsonencode(var.store.theme)}],secrets=[{name="DB_CREDENTIALS",valueFrom=aws_secretsmanager_secret.db.arn}],mountPoints=[{sourceVolume="magento-data",containerPath="/var/www/html/pub/media",readOnly=false}],healthCheck={command=["CMD-SHELL","curl -fsS http://localhost:8080/healthz || exit 1"],interval=30,timeout=5,retries=3,startPeriod=120},logConfiguration={logDriver="awslogs",options={"awslogs-group"=aws_cloudwatch_log_group.this.name,"awslogs-region"=data.aws_region.current.name,"awslogs-stream-prefix"="magento"}}}])
  tags=var.tags
}
resource "aws_lb" "this" { name=substr(var.name,0,32); internal=false; load_balancer_type="application"; security_groups=[aws_security_group.alb.id]; subnets=var.public_subnet_ids; enable_deletion_protection=true; tags=var.tags }
resource "aws_lb_target_group" "this" { name=substr("${var.name}-tg",0,32); port=8080; protocol="HTTP"; vpc_id=var.vpc_id; target_type="ip"; deregistration_delay=30; health_check { path="/healthz"; healthy_threshold=2; unhealthy_threshold=3; matcher="200-399" }; tags=var.tags }
resource "aws_lb_listener" "http" { load_balancer_arn=aws_lb.this.arn; port=80; protocol="HTTP"; default_action { type="forward"; target_group_arn=aws_lb_target_group.this.arn } }
resource "aws_ecs_service" "this" { name=var.name; cluster=aws_ecs_cluster.this.id; task_definition=aws_ecs_task_definition.this.arn; desired_count=var.store.desired_count; launch_type="FARGATE"; platform_version="LATEST"; health_check_grace_period_seconds=180; deployment_minimum_healthy_percent=50; deployment_maximum_percent=200; network_configuration { subnets=var.private_app_subnet_ids; security_groups=[aws_security_group.app.id]; assign_public_ip=false }; load_balancer { target_group_arn=aws_lb_target_group.this.arn; container_name="magento"; container_port=8080 }; depends_on=[aws_lb_listener.http,aws_efs_mount_target.this]; tags=var.tags }
resource "aws_appautoscaling_target" "ecs" { max_capacity=10; min_capacity=2; resource_id="service/${aws_ecs_cluster.this.name}/${aws_ecs_service.this.name}"; scalable_dimension="ecs:service:DesiredCount"; service_namespace="ecs" }
resource "aws_appautoscaling_policy" "cpu" { name="${var.name}-cpu"; policy_type="TargetTrackingScaling"; resource_id=aws_appautoscaling_target.ecs.resource_id; scalable_dimension=aws_appautoscaling_target.ecs.scalable_dimension; service_namespace=aws_appautoscaling_target.ecs.service_namespace; target_tracking_scaling_policy_configuration { target_value=55; predefined_metric_specification { predefined_metric_type="ECSServiceAverageCPUUtilization" }; scale_in_cooldown=300; scale_out_cooldown=60 } }
resource "aws_route53_record" "this" { count=var.route53_zone_id==null?0:1; zone_id=var.route53_zone_id; name=var.store.domain; type="A"; alias { name=aws_lb.this.dns_name; zone_id=aws_lb.this.zone_id; evaluate_target_health=true } }
resource "aws_cloudwatch_metric_alarm" "unhealthy" { alarm_name="${var.name}-unhealthy-hosts"; namespace="AWS/ApplicationELB"; metric_name="UnHealthyHostCount"; statistic="Maximum"; period=60; evaluation_periods=2; threshold=0; comparison_operator="GreaterThanThreshold"; dimensions={TargetGroup=aws_lb_target_group.this.arn_suffix,LoadBalancer=aws_lb.this.arn_suffix}; treat_missing_data="notBreaching"; tags=var.tags }

output "alb_dns_name" { value=aws_lb.this.dns_name }
output "url" { value="http://${var.store.domain}" }
