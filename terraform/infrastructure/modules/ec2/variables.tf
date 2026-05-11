variable "project_name"          { 
    type = string 
}
variable "environment"            { 
    type = string 
}
variable "vpc_id"                 { 
    type = string 
}
variable "subnet_id"              { 
    type = string 
}
variable "instance_type"          { 
    type = string 
}
variable "key_name"               { 
    type = string 
}
variable "ecr_repo_url"           { 
    type = string 
}
variable "app_port"               { 
    type = number 
}
variable "allowed_ssh_cidr"       { 
    type = string 
}
variable "cloudwatch_log_group"   { 
    type = string 
}
