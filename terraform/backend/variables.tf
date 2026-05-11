variable "aws_region" { 
    default = "us-east-1" 
}
variable "project_name" { 
    default = "devops-challenge" 
}
variable "environment"  { 
    default = "dev" 
}

variable "aws_access_key_id" {
  description = "AWS Access Key ID for Terraform to access AWS resources"
  type        = string
  
}
variable "aws_secret_access_key" {
  description = "AWS Secret Access Key for Terraform to access AWS resources"
  type        = string
  
}