#!/bin/bash
set -e

# Colors for output styling
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Check argument
ENV=$1
if [ -z "$ENV" ] || { [ "$ENV" != "dev" ] && [ "$ENV" != "prod" ]; }; then
    echo -e "${RED}Error: Missing or invalid environment.${NC}"
    echo "Usage: ./deploy.sh [dev|prod]"
    exit 1
fi

echo -e "${YELLOW}=== Local Deployment Orchestrator ===${NC}"
echo -e "Target Environment: ${GREEN}$ENV${NC}"

# Map to terraform variables
if [ "$ENV" = "dev" ]; then
    TF_VAR_ENV="development"
else
    TF_VAR_ENV="production"
fi

# 1. Select or create workspace
echo -e "\n${YELLOW}[1/3] Selecting Terraform workspace...${NC}"
if terraform workspace list | grep -q "$ENV"; then
    terraform workspace select "$ENV"
else
    echo "Workspace '$ENV' does not exist. Creating..."
    terraform workspace new "$ENV"
fi

# 2. Run formatting and validation validation check
echo -e "\n${YELLOW}[2/3] Validating configuration code...${NC}"
terraform validate

# 3. Apply changes automatically
echo -e "\n${YELLOW}[3/3] Executing Terraform apply for '$ENV'...${NC}"
terraform apply -auto-approve -var environment_type="$TF_VAR_ENV"

echo -e "\n${GREEN}=== Deployment Complete for $ENV ===${NC}"
if [ "$ENV" = "dev" ]; then
    echo "Grafana URL: $(terraform output -raw grafana_url)"
fi
