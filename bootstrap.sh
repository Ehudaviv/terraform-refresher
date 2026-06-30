#!/usr/bin/env bash

set -euo pipefail

# Text colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${YELLOW}=== Pre-requisite Tool Check ===${NC}"

# Check command utility
check_cmd() {
    local cmd="$1"
    if command -v "$cmd" >/dev/null 2>&1; then
        echo -e "  [${GREEN}✓${NC}] $cmd is installed: $(which "$cmd")"
        return 0
    else
        echo -e "  [${RED}✗${NC}] $cmd is NOT installed."
        return 1
    fi
}

ERR_COUNT=0

check_cmd "docker" || ERR_COUNT=$((ERR_COUNT + 1))
check_cmd "terraform" || ERR_COUNT=$((ERR_COUNT + 1))
check_cmd "aws" || ERR_COUNT=$((ERR_COUNT + 1))
check_cmd "git" || ERR_COUNT=$((ERR_COUNT + 1))

if [ $ERR_COUNT -gt 0 ]; then
    echo -e "\n${RED}Error: Pre-requisite check failed. Please install the missing tools and try again.${NC}"
    exit 1
fi

echo -e "${GREEN}All local tools are present!${NC}\n"

echo -e "${YELLOW}=== LocalStack Initialization ===${NC}"

# Start LocalStack via docker run directly
if docker ps -a --format '{{.Names}}' | grep -Eq "^localstack$"; then
    echo "LocalStack container already exists. Starting it..."
    docker start localstack
else
    echo "Creating and starting new LocalStack container..."
    docker run -d \
      --name localstack \
      -p 127.0.0.1:4566:4566 \
      -p 127.0.0.1:4510-4559:4510-4559 \
      -v "$(pwd)/localstack_data:/var/lib/localstack" \
      -v "/var/run/docker.sock:/var/run/docker.sock" \
      -e SERVICES=s3,dynamodb,ec2,rds,iam,ssm \
      -e DEBUG=1 \
      -e AWS_DEFAULT_REGION=us-east-1 \
      localstack/localstack:3.4.0
fi

echo "Waiting for LocalStack to be fully ready..."
MAX_ATTEMPTS=30
ATTEMPT=0
READY=false

while [ $ATTEMPT -lt $MAX_ATTEMPTS ]; do
    # Try fetching health status
    if curl -s http://localhost:4566/_localstack/health | grep -q '"s3":' 2>/dev/null; then
        READY=true
        break
    fi
    ATTEMPT=$((ATTEMPT + 1))
    echo -n "."
    sleep 2
done

echo ""

if [ "$READY" = "true" ]; then
    echo -e "${GREEN}LocalStack is healthy and ready!${NC}"
    
    # Configure mock AWS CLI profile
    echo -e "\n${YELLOW}Configuring AWS CLI mock credentials for LocalStack...${NC}"
    mkdir -p ~/.aws
    aws configure set aws_access_key_id mock_key --profile localstack
    aws configure set aws_secret_access_key mock_secret --profile localstack
    aws configure set region us-east-1 --profile localstack
    aws configure set output json --profile localstack
    
    echo -e "${GREEN}Mock AWS profile 'localstack' is configured.${NC}"
else
    echo -e "${RED}Error: LocalStack failed to initialize within the timeout period.${NC}"
    echo "Check container logs with: docker logs localstack"
    exit 1
fi

echo -e "\n${YELLOW}=== Deploying Local S3/DynamoDB Backend ===${NC}"
echo "Running Terraform bootstrap in 'bootstrap/' directory..."
terraform -chdir=bootstrap init -input=false
terraform -chdir=bootstrap apply -auto-approve -input=false
echo -e "${GREEN}Local state bucket and locks table created in LocalStack.${NC}"

echo -e "\n${YELLOW}=== Initializing Root Terraform Backend ===${NC}"
terraform init -input=false

echo -e "\n${YELLOW}=== Configuring Terraform Workspaces ===${NC}"
# Check if dev workspace exists, if not create it
if terraform workspace list | grep -q 'dev'; then
    echo "Workspace 'dev' already exists."
else
    terraform workspace new dev
fi

# Check if prod workspace exists, if not create it
if terraform workspace list | grep -q 'prod'; then
    echo "Workspace 'prod' already exists."
else
    terraform workspace new prod
fi

# Switch to dev by default
terraform workspace select dev

echo -e "\n${GREEN}=== Bootstrap Successful! ===${NC}"
echo -e "LocalStack is active, remote state S3/DynamoDB backend is provisioned, and workspaces are initialized."
echo -e "Current active workspace: ${YELLOW}$(terraform workspace show)${NC}"
echo -e "You can run queries using: ${YELLOW}aws --endpoint-url=http://localhost:4566 --profile localstack <service> ...${NC}"
