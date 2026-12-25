variable "name" { type = string }
variable "vpc_cidr" { type = string }
variable "availability_zones" { type = list(string) }
variable "tags" { type = map(string) }

resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_support   = true
  enable_dns_hostnames = true
  tags = merge(var.tags, { Name = var.name })
}
resource "aws_internet_gateway" "this" { vpc_id = aws_vpc.this.id; tags = var.tags }

resource "aws_subnet" "public" {
  count                   = 3
  vpc_id                  = aws_vpc.this.id
  availability_zone       = var.availability_zones[count.index]
  cidr_block              = cidrsubnet(var.vpc_cidr, 4, count.index)
  map_public_ip_on_launch = true
  tags = merge(var.tags, { Name = "${var.name}-public-${count.index + 1}" })
}
resource "aws_subnet" "app" {
  count             = 3
  vpc_id            = aws_vpc.this.id
  availability_zone = var.availability_zones[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 3)
  tags = merge(var.tags, { Name = "${var.name}-app-${count.index + 1}" })
}
resource "aws_subnet" "data" {
  count             = 3
  vpc_id            = aws_vpc.this.id
  availability_zone = var.availability_zones[count.index]
  cidr_block        = cidrsubnet(var.vpc_cidr, 4, count.index + 6)
  tags = merge(var.tags, { Name = "${var.name}-data-${count.index + 1}" })
}
resource "aws_eip" "nat" { count = 3; domain = "vpc"; tags = var.tags }
resource "aws_nat_gateway" "this" {
  count         = 3
  allocation_id = aws_eip.nat[count.index].id
  subnet_id     = aws_subnet.public[count.index].id
  depends_on    = [aws_internet_gateway.this]
  tags          = var.tags
}
resource "aws_route_table" "public" { vpc_id = aws_vpc.this.id; tags = var.tags }
resource "aws_route" "internet" { route_table_id = aws_route_table.public.id; destination_cidr_block = "0.0.0.0/0"; gateway_id = aws_internet_gateway.this.id }
resource "aws_route_table_association" "public" { count = 3; subnet_id = aws_subnet.public[count.index].id; route_table_id = aws_route_table.public.id }
resource "aws_route_table" "private" { count = 3; vpc_id = aws_vpc.this.id; tags = var.tags }
resource "aws_route" "nat" { count = 3; route_table_id = aws_route_table.private[count.index].id; destination_cidr_block = "0.0.0.0/0"; nat_gateway_id = aws_nat_gateway.this[count.index].id }
resource "aws_route_table_association" "app" { count = 3; subnet_id = aws_subnet.app[count.index].id; route_table_id = aws_route_table.private[count.index].id }
resource "aws_route_table_association" "data" { count = 3; subnet_id = aws_subnet.data[count.index].id; route_table_id = aws_route_table.private[count.index].id }

output "vpc_id" { value = aws_vpc.this.id }
output "public_subnet_ids" { value = aws_subnet.public[*].id }
output "private_app_subnet_ids" { value = aws_subnet.app[*].id }
output "private_data_subnet_ids" { value = aws_subnet.data[*].id }
