#!/usr/bin/env bash
# scripts/setup-ecr.sh
# Run this ONCE to create the ECR repository before your first deployment.
# Usage: bash scripts/setup-ecr.sh [region] [repo-name]

set -euo pipefail

AWS_REGION="${1:-us-east-1}"
REPO_NAME="${2:-devops-challenge}"

echo "Creating ECR repository: ${REPO_NAME} in ${AWS_REGION}"

ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

# Create repo if it doesn't exist
aws ecr describe-repositories \
  --repository-names "${REPO_NAME}" \
  --region "${AWS_REGION}" 2>/dev/null || \
aws ecr create-repository \
  --repository-name "${REPO_NAME}" \
  --region "${AWS_REGION}" \
  --image-scanning-configuration scanOnPush=true \
  --encryption-configuration encryptionType=AES256

# Set lifecycle policy (keep last 10 images)
aws ecr put-lifecycle-policy \
  --repository-name "${REPO_NAME}" \
  --region "${AWS_REGION}" \
  --lifecycle-policy-text '{
    "rules": [
      {
        "rulePriority": 1,
        "description": "Keep last 10 images",
        "selection": {
          "tagStatus": "any",
          "countType": "imageCountMoreThan",
          "countNumber": 10
        },
        "action": { "type": "expire" }
      }
    ]
  }'

ECR_URL="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com/${REPO_NAME}"

echo ""
echo "✅ ECR repository ready."
echo "   URL: ${ECR_URL}"
echo ""
echo "Add this to your terraform.tfvars:"
echo "   ecr_repo_url = \"${ECR_URL}\""
echo ""
echo "Add this to GitHub secrets:"
echo "   AWS_ACCESS_KEY_ID     = <your-access-key>"
echo "   AWS_SECRET_ACCESS_KEY = <your-secret-key>"
echo "   EC2_HOST              = <ec2-public-ip-after-terraform-apply>"
echo "   EC2_SSH_PRIVATE_KEY   = <contents-of-your-pem-file>"
