#!/bin/bash
# Log userdata execution progress to console and log files
exec > >(tee /var/log/user-data.log|logger -t user-data -s 2>/dev/console) 2>&1

echo "=== Starting Compute Instance Bootstrapping ==="

# 1. Update packages and install Docker
apt-get update -y
apt-get install -y docker.io unzip curl

# Start and enable Docker daemon
systemctl start docker
systemctl enable docker

# Install AWS CLI v2 for credentials querying
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
./aws/install --update
rm -rf awscliv2.zip aws

echo "=== Fetching Database Secrets from SSM Parameter Store ==="
AWS_REGION="us-east-1"
SSM_PARAM_PATH="${ssm_password_path}"

# Poll SSM with exponential backoff until the secret parameter is retrieved
for i in {1..5}; do
  DB_PASSWORD=$(aws ssm get-parameter --name "$SSM_PARAM_PATH" --with-decryption --region "$AWS_REGION" --query "Parameter.Value" --output text 2>/dev/null)
  if [ ! -z "$DB_PASSWORD" ]; then
    echo "Successfully retrieved database password from Parameter Store."
    break
  fi
  echo "SSM parameter not available yet. Retrying in $((2 ** i)) seconds..."
  sleep $((2 ** i))
done

# If retrieval fails, use a fallback local password if we are emulating locally in LocalStack
if [ -z "$DB_PASSWORD" ]; then
  echo "Warning: Failed to retrieve database password from SSM. Falling back to local password."
  DB_PASSWORD="password123"
fi

echo "=== Launching Grafana Container ==="
# 3. Spin up Grafana connecting directly to PostgreSQL engine
docker run -d \
  --name=grafana \
  -p 3000:3000 \
  -e "GF_DATABASE_TYPE=postgres" \
  -e "GF_DATABASE_HOST=${db_endpoint}" \
  -e "GF_DATABASE_NAME=${db_name}" \
  -e "GF_DATABASE_USER=${db_username}" \
  -e "GF_DATABASE_PASSWORD=$DB_PASSWORD" \
  -e "GF_DATABASE_SSL_MODE=disable" \
  --restart always \
  grafana/grafana:10.1.0

echo "=== Compute Instance Bootstrapping Complete ==="
