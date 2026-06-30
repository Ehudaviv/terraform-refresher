resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name        = "${var.environment}-vpc"
    Environment = var.environment
  }
}

resource "aws_subnet" "subnets" {
  for_each = var.subnet_config

  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value.cidr_block
  availability_zone = each.value.availability_zone

  tags = {
    Name        = "${var.environment}-${each.key}"
    Type        = each.value.type
    Environment = var.environment
  }
}

locals {
  public_subnets       = { for k, v in aws_subnet.subnets : k => v if v.tags["Type"] == "public" }
  private_app_subnets  = { for k, v in aws_subnet.subnets : k => v if v.tags["Type"] == "private_app" }
  private_data_subnets = { for k, v in aws_subnet.subnets : k => v if v.tags["Type"] == "private_data" }

  # NAT Gateway Strategy:
  # In prod: 1 NAT Gateway per AZ (using public subnets as anchor keys) for HA.
  # In dev: 1 NAT Gateway total (using the first public subnet) to save resources.
  nat_gateway_keys = var.environment == "prod" ? keys(local.public_subnets) : slice(keys(local.public_subnets), 0, 1)

  # Route table association mapping for Private Application subnets
  private_app_rt_association = {
    for k, v in local.private_app_subnets : k => (
      var.environment == "prod" ?
      [for pk, pv in local.public_subnets : pk if pv.availability_zone == v.availability_zone][0] :
      local.nat_gateway_keys[0]
    )
  }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name        = "${var.environment}-igw"
    Environment = var.environment
  }
}

resource "aws_eip" "nat" {
  for_each = toset(local.nat_gateway_keys)
  domain   = "vpc"

  tags = {
    Name        = "${var.environment}-nat-eip-${each.key}"
    Environment = var.environment
  }
}

resource "aws_nat_gateway" "nat" {
  for_each      = toset(local.nat_gateway_keys)
  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = local.public_subnets[each.key].id

  tags = {
    Name        = "${var.environment}-nat-gw-${each.key}"
    Environment = var.environment
  }
}

# Route Tables
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = {
    Name        = "${var.environment}-public-rt"
    Environment = var.environment
  }
}

resource "aws_route_table" "private_app" {
  for_each = toset(local.nat_gateway_keys)
  vpc_id   = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.nat[each.key].id
  }

  tags = {
    Name        = "${var.environment}-private-app-rt-${each.key}"
    Environment = var.environment
  }
}

resource "aws_route_table" "private_data" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name        = "${var.environment}-private-data-rt"
    Environment = var.environment
  }
}

# Route Table Associations
resource "aws_route_table_association" "public" {
  for_each       = local.public_subnets
  subnet_id      = each.value.id
  route_table_id = aws_route_table.public.id
}

resource "aws_route_table_association" "private_app" {
  for_each       = local.private_app_subnets
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private_app[local.private_app_rt_association[each.key]].id
}

resource "aws_route_table_association" "private_data" {
  for_each       = local.private_data_subnets
  subnet_id      = each.value.id
  route_table_id = aws_route_table.private_data.id
}
