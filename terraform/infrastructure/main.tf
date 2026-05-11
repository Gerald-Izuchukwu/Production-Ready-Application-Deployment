#VPC Module 
module "vpc" {
  source = "./modules/vpc"

  project_name       = var.project_name
  environment        = var.environment
  vpc_cidr           = var.vpc_cidr
  public_subnet_cidr = var.public_subnet_cidr
  aws_region         = var.aws_region
}

# ─── EC2 Module 
module "ec2" {
  source = "./modules/ec2"

  project_name      = var.project_name
  environment       = var.environment
  vpc_id            = module.vpc.vpc_id
  subnet_id         = module.vpc.public_subnet_id
  instance_type     = var.instance_type
  key_name          = var.key_name
  ecr_repo_url      = var.ecr_repo_url
  app_port          = var.app_port
  allowed_ssh_cidr  = var.allowed_ssh_cidr
  cloudwatch_log_group = module.monitoring.log_group_name
}

# ─── Monitoring Module ────────────────────────────────────────────────────────
module "monitoring" {
  source = "./modules/monitoring"

  project_name     = var.project_name
  environment      = var.environment
  instance_id      = module.ec2.instance_id
  alarm_email      = var.alarm_email
}
