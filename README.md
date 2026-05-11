# DevOps Challenge — Production-Ready Deployment

[![CI/CD Pipeline](https://github.com/YOUR_USERNAME/devops-challenge/actions/workflows/ci-cd.yml/badge.svg)](https://github.com/YOUR_USERNAME/devops-challenge/actions/workflows/ci-cd.yml)

A production-ready application deployment using AWS EC2, Terraform, Docker, GitHub Actions CI/CD, and CloudWatch monitoring.

---

## Architecture Overview

```
┌─────────────────────────────────────────────────────────┐
│                        Internet                          │
└────────────────────────┬────────────────────────────────┘
                         │
                    ┌────▼─────┐
                    │  Route53 │ (optional, custom domain)
                    └────┬─────┘
                         │
              ┌──────────▼───────────┐
              │   Elastic IP (EIP)   │
              └──────────┬───────────┘
                         │
         ┌───────────────▼────────────────┐
         │         AWS VPC (10.0.0.0/16)  │
         │  ┌─────────────────────────┐   │
         │  │  Public Subnet          │   │
         │  │  (10.0.1.0/24)          │   │
         │  │  ┌──────────────────┐   │   │
         │  │  │  EC2 t3.micro    │   │   │
         │  │  │  ┌────────────┐  │   │   │
         │  │  │  │Docker:3000 │  │   │   │
         │  │  │  │ Node.js App│  │   │   │
         │  │  │  └────────────┘  │   │   │
         │  │  │  CW Agent        │   │   │
         │  │  └──────────────────┘   │   │
         │  └─────────────────────────┘   │
         │         IGW                    │
         └────────────────────────────────┘
                         │
         ┌───────────────▼────────────────┐
         │          AWS Services          │
         │  ┌────────┐  ┌─────────────┐  │
         │  │  ECR   │  │ CloudWatch  │  │
         │  │(Images)│  │ Logs/Alarms │  │
         │  └────────┘  └─────────────┘  │
         │       ┌─────────────┐          │
         │       │  SNS/Email  │          │
         │       │   Alerts    │          │
         │       └─────────────┘          │
         └────────────────────────────────┘

GitHub Actions CI/CD:
  Push to main → Test → Build & Push (ECR) → SSH Deploy → Health Check
```

### Components

| Component | Technology | Purpose |
|---|---|---|
| Application | Node.js / Express | REST API with `/`, `/health`, `/info` endpoints |
| Container | Docker (multi-stage) | Isolated, reproducible builds with non-root user |
| Infrastructure | Terraform (modular) | VPC, EC2, IAM, Security Groups, Elastic IP |
| Registry | Amazon ECR | Private Docker image storage with lifecycle policy |
| CI/CD | GitHub Actions | Automated test → build → security scan → deploy |
| Monitoring | AWS CloudWatch | Logs, custom metrics, alarms, dashboard |
| Alerts | SNS + Email | CPU, memory, disk, and status check alarms |

---

## Repository Structure

```
devops-challenge/
├── app/
│   ├── src/
│   │   ├── index.js          # Express application
│   │   └── index.test.js     # Jest test suite
│   ├── Dockerfile            # Multi-stage build (deps → test → production)
│   ├── .dockerignore
│   └── package.json
├── terraform/
│   ├── main.tf               # Root module — composes all modules
│   ├── variables.tf          # Input variable declarations
│   ├── outputs.tf            # Output values (IP, URLs, etc.)
│   ├── terraform.tfvars.example
│   └── modules/
│       ├── vpc/              # VPC, subnets, IGW, route tables
│       ├── ec2/              # Instance, IAM role, security group, user data
│       └── monitoring/       # CloudWatch log group, alarms, SNS, dashboard
├── .github/
│   └── workflows/
│       └── ci-cd.yml         # Full CI/CD pipeline (3 jobs)
├── scripts/
│   └── setup-ecr.sh          # One-time ECR repo creation
└── README.md
```

---

## Prerequisites

- AWS account with programmatic access (IAM user with EC2, ECR, CloudWatch, VPC permissions)
- Terraform ≥ 1.6
- An existing EC2 key pair in your target region
- GitHub repository with Actions enabled

---

## Deployment Steps

### Step 1 — Create ECR Repository

```bash
# Creates the ECR repo and prints the URL + secrets you need
bash scripts/setup-ecr.sh us-east-1 devops-challenge
```

### Step 2 — Configure Terraform

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values
```

Key values to fill in:

```hcl
key_name      = "your-ec2-keypair"
ecr_repo_url  = "123456789012.dkr.ecr.us-east-1.amazonaws.com/devops-challenge"
alarm_email   = "you@example.com"
allowed_ssh_cidr = "YOUR_IP/32"
```

### Step 3 — Provision Infrastructure

```bash
cd terraform
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

After apply, note the outputs:

```
app_url                = "http://1.2.3.4:3000"
instance_id            = "i-0abc123..."
cloudwatch_dashboard_url = "https://console.aws.amazon.com/..."
ssh_command            = "ssh -i ~/.ssh/your-key.pem ec2-user@1.2.3.4"
```

### Step 4 — Configure GitHub Secrets

In your GitHub repository → Settings → Secrets and variables → Actions, add:

| Secret | Value |
|---|---|
| `AWS_ACCESS_KEY_ID` | Your IAM access key |
| `AWS_SECRET_ACCESS_KEY` | Your IAM secret key |
| `EC2_HOST` | EC2 public IP (from Terraform output) |
| `EC2_SSH_PRIVATE_KEY` | Full contents of your `.pem` file |

### Step 5 — Trigger First Deployment

```bash
git add .
git commit -m "feat: initial deployment"
git push origin main
```

GitHub Actions will automatically run the full pipeline. Monitor it in the **Actions** tab.

### Step 6 — Verify

```bash
# Health check
curl http://<EC2_PUBLIC_IP>:3000/health

# App info
curl http://<EC2_PUBLIC_IP>:3000/
```

Expected response:
```json
{
  "status": "healthy",
  "timestamp": "2025-01-01T00:00:00.000Z",
  "uptime": 42.5
}
```

---

## CI/CD Pipeline

The pipeline has three sequential jobs:

```
[Push to main]
      │
      ▼
┌──────────┐     ┌──────────────────┐     ┌──────────────┐
│   Test   │────▶│  Build & Push    │────▶│    Deploy    │
│          │     │  (ECR)           │     │  (EC2 SSH)   │
│ npm test │     │  docker build    │     │  docker pull │
│ coverage │     │  trivy scan      │     │  docker run  │
└──────────┘     │  docker push     │     │  healthcheck │
                 └──────────────────┘     └──────────────┘
```

- **Test** — runs on every push and PR; installs deps and runs Jest
- **Build & Push** — main branch only; builds multi-stage image, scans with Trivy, pushes to ECR with SHA tag + `latest`
- **Deploy** — requires `production` environment approval (configurable); SSH deploys to EC2, waits for health check, logs to CloudWatch

---

## Monitoring & Alerting

### CloudWatch Log Groups

| Log Group | Contents |
|---|---|
| `/devops-challenge/production/app` | Application stdout/stderr (JSON) |
| `/devops-challenge/production/deployments` | Deployment events from GitHub Actions |

### Alarms

| Alarm | Threshold | Action |
|---|---|---|
| `cpu-high` | CPU > 80% for 4 min | SNS email |
| `memory-high` | Memory > 85% for 4 min | SNS email |
| `disk-high` | Disk > 85% | SNS email |
| `instance-status` | Status check failed | SNS email |

### Dashboard

After `terraform apply`, visit the CloudWatch dashboard URL from outputs to see CPU, memory, network, disk, and recent application logs in one view.

---

## Design Decisions

### EC2 over ECS/EKS
Chosen for simplicity and cost. ECS adds value with task definitions and service auto-scaling; EKS adds Kubernetes orchestration — both are overkill for a single-service challenge. EC2 with Docker + systemd provides the same reliability with lower operational overhead.

### Elastic IP over ALB
An ALB adds ~$18/month cost and DNS complexity for a single instance. Elastic IP gives a stable endpoint without cost until EC2 is stopped. In production with multiple instances, I would add an ALB.

### Multi-stage Dockerfile
The Dockerfile has three stages: `deps` (production packages only), `test` (runs the test suite during build), and `production` (minimal final image with non-root user). This keeps the production image small and ensures tests always pass before an image is promoted.

### SSH Deploy over SSM/CodeDeploy
SSH is the simplest reliable approach that doesn't require additional AWS services. SSM Session Manager would eliminate the need for an open SSH port and is preferable in hardened environments — I've kept SSH restricted to a specific CIDR as a compromise.

### Modular Terraform
Three modules (vpc, ec2, monitoring) with clean interfaces. This lets you swap the EC2 module for an ECS module later without touching networking or monitoring code.

### JSON Structured Logging
Application logs use JSON format. This makes CloudWatch Insights queries straightforward: `fields @timestamp, @message | filter level = "error"`.

---

## Assumptions

- Single availability zone is acceptable for this challenge (production would use multi-AZ)
- `t3.micro` is sufficient; scale instance type via `instance_type` variable
- The EC2 instance has direct internet access (public subnet with IGW) — a NAT Gateway is unnecessary for a single-server setup
- IMDSv2 is enforced on the instance (`http_tokens = required`)

---

## Limitations & Improvements

| Limitation | Improvement |
|---|---|
| Single instance, no HA | Add ALB + Auto Scaling Group with min=2 instances |
| Public subnet | Move app to private subnet + NAT Gateway for egress |
| SSH key in GitHub secrets | Replace with AWS SSM Session Manager (no open port 22) |
| No TLS | Add ACM certificate + ALB HTTPS listener |
| No blue/green deploys | Use CodeDeploy or ECS rolling updates |
| Terraform state is local | Configure S3 + DynamoDB backend for team use |
| Alarms only for infra | Add application-level custom metrics (request rate, error rate, latency) |
