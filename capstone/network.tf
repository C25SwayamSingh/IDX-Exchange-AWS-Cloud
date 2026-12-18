# This is the same network I built by hand in Week 5, but written as code. The load balancer goes in the
# public subnets and the app goes in the private subnets. The NAT gateway lets the private app reach ECR
# and other AWS services.
module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "5.8.1"

  name = "${var.name}-vpc"
  cidr = "10.2.0.0/16"

  azs             = ["${var.region}a", "${var.region}b"]
  public_subnets  = ["10.2.1.0/24", "10.2.2.0/24"]
  private_subnets = ["10.2.101.0/24", "10.2.102.0/24"]

  enable_nat_gateway   = true
  single_nat_gateway   = true # only one NAT to save money (I explain the risk in the DR runbook)
  enable_dns_hostnames = true
}

# This lets the app talk to DynamoDB without going through the NAT gateway.
# Gateway endpoints are free, so this also saves money.
resource "aws_vpc_endpoint" "dynamodb" {
  vpc_id            = module.vpc.vpc_id
  service_name      = "com.amazonaws.${var.region}.dynamodb"
  vpc_endpoint_type = "Gateway"
  route_table_ids   = module.vpc.private_route_table_ids
}

resource "aws_security_group" "alb" {
  name        = "${var.name}-alb-sg"
  description = "Public HTTP into the load balancer"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}

resource "aws_security_group" "task" {
  name        = "${var.name}-task-sg"
  description = "App port reachable only from the load balancer"
  vpc_id      = module.vpc.vpc_id

  ingress {
    description     = "8080 from the ALB security group only"
    from_port       = 8080
    to_port         = 8080
    protocol        = "tcp"
    security_groups = [aws_security_group.alb.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }
}
