locals {
  name_prefix = "${var.project_name}-${var.environment}"
}

# ─── Data Sources ─────────────────────────────────────────────────────────────
data "aws_ami" "amazon_linux_2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_region" "current" {}
data "aws_caller_identity" "current" {}

# ─── IAM Role for EC2 ─────────────────────────────────────────────────────────
resource "aws_iam_role" "ec2_role" {
  name = "${local.name_prefix}-ec2-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

# ECR read access
resource "aws_iam_role_policy" "ecr_policy" {
  name = "${local.name_prefix}-ecr-policy"
  role = aws_iam_role.ec2_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ecr:GetAuthorizationToken",
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = "*"
      }
    ]
  })
}

# CloudWatch Logs + Metrics access
resource "aws_iam_role_policy_attachment" "cloudwatch" {
  role       = aws_iam_role.ec2_role.name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_iam_instance_profile" "ec2_profile" {
  name = "${local.name_prefix}-ec2-profile"
  role = aws_iam_role.ec2_role.name
}

# ─── Security Group ───────────────────────────────────────────────────────────
resource "aws_security_group" "app" {
  name        = "${local.name_prefix}-app-sg"
  description = "Security group for the application EC2 instance"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.allowed_ssh_cidr]
  }

  ingress {
    description = "App port"
    from_port   = var.app_port
    to_port     = var.app_port
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${local.name_prefix}-app-sg"
  }
}

# ─── User Data Script ─────────────────────────────────────────────────────────
locals {
  user_data = <<-EOF
    #!/bin/bash
    set -euo pipefail

    # Logging
    exec > >(tee /var/log/user-data.log | logger -t user-data) 2>&1
    echo "=== Starting user data script ==="

    # Update system
    dnf update -y

    # Install Docker
    dnf install -y docker
    systemctl enable docker
    systemctl start docker
    usermod -aG docker ec2-user

    # Install AWS CLI v2
    dnf install -y awscli

    # Install CloudWatch agent
    dnf install -y amazon-cloudwatch-agent

    # Write CloudWatch agent config
    cat > /opt/aws/amazon-cloudwatch-agent/bin/config.json <<'CWCONFIG'
    {
      "agent": {
        "metrics_collection_interval": 60,
        "run_as_user": "root",
        "logfile": "/opt/aws/amazon-cloudwatch-agent/logs/amazon-cloudwatch-agent.log"
      },
      "logs": {
        "logs_collected": {
          "files": {
            "collect_list": [
              {
                "file_path": "/var/log/app/*.log",
                "log_group_name": "${var.cloudwatch_log_group}",
                "log_stream_name": "{instance_id}/app",
                "timestamp_format": "%Y-%m-%dT%H:%M:%S"
              },
              {
                "file_path": "/var/log/docker.log",
                "log_group_name": "${var.cloudwatch_log_group}",
                "log_stream_name": "{instance_id}/docker"
              }
            ]
          }
        }
      },
      "metrics": {
        "namespace": "DevOpsChallenge/EC2",
        "metrics_collected": {
          "cpu": {
            "measurement": ["cpu_usage_idle", "cpu_usage_user", "cpu_usage_system"],
            "metrics_collection_interval": 60
          },
          "mem": {
            "measurement": ["mem_used_percent", "mem_available"],
            "metrics_collection_interval": 60
          },
          "disk": {
            "measurement": ["disk_used_percent"],
            "resources": ["/"],
            "metrics_collection_interval": 300
          }
        },
        "append_dimensions": {
          "InstanceId": "$${aws:InstanceId}",
          "Environment": "${var.environment}"
        }
      }
    }
    CWCONFIG

    # Start CloudWatch agent
    /opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
      -a fetch-config \
      -m ec2 \
      -s \
      -c file:/opt/aws/amazon-cloudwatch-agent/bin/config.json

    systemctl enable amazon-cloudwatch-agent
    systemctl start amazon-cloudwatch-agent

    # Create app log directory
    mkdir -p /var/log/app

    # ECR login and pull
    AWS_REGION="${data.aws_region.current.name}"
    ECR_URL="${var.ecr_repo_url}"
    ACCOUNT_ID="${data.aws_caller_identity.current.account_id}"

    aws ecr get-login-password --region $AWS_REGION | \
      docker login --username AWS --password-stdin "$ECR_URL"

    docker pull "$ECR_URL:latest"

    # Create systemd service for the app
    cat > /etc/systemd/system/app.service <<'SYSTEMD'
    [Unit]
    Description=DevOps Challenge App
    After=docker.service
    Requires=docker.service

    [Service]
    Restart=always
    RestartSec=5
    ExecStartPre=-/usr/bin/docker rm -f devops-app
    ExecStart=/usr/bin/docker run --rm \
      --name devops-app \
      -p ${var.app_port}:3000 \
      -e NODE_ENV=production \
      -e APP_VERSION=%i \
      --log-driver=awslogs \
      --log-opt awslogs-region=${data.aws_region.current.name} \
      --log-opt awslogs-group=${var.cloudwatch_log_group} \
      --log-opt awslogs-stream=docker/${data.aws_caller_identity.current.account_id} \
      ${var.ecr_repo_url}:latest
    ExecStop=/usr/bin/docker stop devops-app

    [Install]
    WantedBy=multi-user.target
    SYSTEMD

    systemctl daemon-reload
    systemctl enable app.service
    systemctl start app.service

    echo "=== User data script complete ==="
  EOF
}

# ─── EC2 Instance ─────────────────────────────────────────────────────────────
resource "aws_instance" "app" {
  ami                         = data.aws_ami.amazon_linux_2023.id
  instance_type               = var.instance_type
  key_name                    = var.key_name
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.ec2_profile.name
  associate_public_ip_address = true

  user_data                   = base64encode(local.user_data)
  user_data_replace_on_change = false  # Don't destroy instance on userdata change

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"  # IMDSv2 required
    http_put_response_hop_limit = 1
  }

  tags = {
    Name = "${local.name_prefix}-app-server"
  }

  lifecycle {
    ignore_changes = [ami]  # Don't replace on new AMI
  }
}

# ─── Elastic IP ───────────────────────────────────────────────────────────────
resource "aws_eip" "app" {
  instance = aws_instance.app.id
  domain   = "vpc"

  tags = {
    Name = "${local.name_prefix}-eip"
  }

  depends_on = [aws_instance.app]
}
