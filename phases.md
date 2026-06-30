# Project Breakdown: Advanced 3-Tier Infrastructure & Observability Stack

This document outlines the phased roadmap for building and deploying the production-grade, highly-available 3-tier AWS architecture on LocalStack using Terraform. It defines clear boundaries, deliverables, validation criteria, and manual verification checkpoints for each phase.

---

## Architecture Overview

```mermaid
graph TD
    subgraph "LocalStack (AWS Emulator)"
        subgraph "VPC (10.0.0.0/16)"
            subgraph "Public Subnets (Multi-AZ)"
                ALB["Application Load Balancer (ALB)"]
            end
            
            subgraph "Private Application Subnets (Multi-AZ)"
                direction TB
                ASG["Auto Scaling Group (prod)"]
                EC2_Dev["Single EC2 Instance (dev)"]
                
                subgraph "Compute Instances"
                    Docker["Docker Engine"]
                    Grafana["Grafana Container (Port 3000)"]
                end
            end
            
            subgraph "Private Data Subnets (Multi-AZ)"
                RDS_Prod["RDS DB Instance - Multi-AZ (prod)"]
                RDS_Dev["RDS DB Instance - Single-AZ (dev)"]
            end
        end

        subgraph "Security & Secrets Management"
            SSM["SSM Parameter Store\n(SecureString: db_password)"]
            IAM["IAM Instance Profile\n(SSM Read-Only Policy)"]
        end

        subgraph "S3 & DynamoDB (Backend)"
            S3["S3 Bucket\n(State Storage)"]
            Dynamo["DynamoDB Table\n(Locking)"]
        end
    end

    User(["Operator / User"]) -->|HTTP Port 80| ALB
    ALB -->|Port 3000| Grafana
    EC2_Dev -->|Port 5432 / 3306| RDS_Dev
    ASG -->|Port 5432 / 3306| RDS_Prod
    Grafana -->|Fetch Password| SSM
    EC2_Dev -.->|Assumes Role| IAM
    ASG -.->|Assumes Role| IAM
```

---

## Strategic Design Decisions & Architectural Challenges

### 1. LocalStack Backend Bootstrap (The Chicken-and-Egg Problem)
* **Challenge:** Terraform cannot use an S3/DynamoDB backend that does not exist yet. We cannot provision the backend S3 bucket and DynamoDB table with the same Terraform config that relies on them for remote state.
* **Solution:** We will establish a two-step initialization process:
  1. A lightweight **Bootstrap Shell Script** (`bootstrap.sh`) that verifies local environment dependencies (Docker, LocalStack, Terraform, AWS CLI / awslocal, Git), starts LocalStack, and runs a local-only Terraform configuration to provision the state bucket and lock table inside LocalStack.
  2. The main infrastructure Terraform config, which is then initialized with the S3 backend configured to point to LocalStack's endpoint (`http://localhost:4566`).

### 2. Dynamically Enforcing `prevent_destroy` in workspaces
* **Challenge:** Terraform's `lifecycle` blocks (specifically `prevent_destroy`) do not support dynamic variables, locals, or functions. The expression must be a static literal boolean (`true` or `false`).
* **Solution:** We will separate the DB resources into two declarations:
  - `aws_db_instance.database_prod` with `count = terraform.workspace == "prod" ? 1 : 0` and `prevent_destroy = true`.
  - `aws_db_instance.database_dev` with `count = terraform.workspace != "prod" ? 1 : 0` and `prevent_destroy = false` (or omitted).
  This enforces the production safety guardrail while maintaining developer velocity in non-prod environments.

### 3. Least-Privilege IAM & Security Group Chaining
* **Challenge:** Ensuring compute nodes can *only* access their specific parameter and preventing lateral network movement.
* **Solution:** 
  - **Network:** The RDS Security Group will accept ingress *only* from the specific Compute Security Group ID. No CIDR blocks will be used for internal database routing.
  - **IAM:** The Instance Profile IAM role will contain an inline policy with a restricted Resource ARN targeting only the SSM Parameter created for the database credentials.

---

## Gateways & Progression Process for Each Phase

To align with high-quality production guardrails and educational clarity:
1. **Develop Phase:** Implement the resources/code defined in the phase.
2. **Stop and Verify:** The agent will pause and present specific manual verification steps (AWS CLI queries, state inspection, endpoint verification) showing that everything works.
3. **Explicit User Approval:** We wait for the user to explicitly review and approve the phase completion.
4. **Phase Summary & Learnings:** Once approved, the agent will write a dedicated Markdown file `summaries/phase_<N>_summary.md` detailing:
   - What was built and why.
   - Design trade-offs and crucial choices for learning.
   - State/Configuration insights.
5. **Git Commit:** Commit all current modifications and summaries to Git to maintain a clean git history.
6. **Move On:** Proceed to the next phase.

---

## Detailed Project Phases

### Phase 1: LocalStack & S3 Backend Bootstrapping
Configure the local emulation environment, check tool prerequisites, and initialize remote state management with state locking.

* **Tasks:**
  1. Create a `bootstrap.sh` script to verify that required tools are installed:
     - `docker` (and docker-compose)
     - `localstack`
     - `terraform`
     - `aws` or `awslocal`
     - `git`
  2. Implement a `docker-compose.yml` to launch LocalStack with S3, DynamoDB, VPC, EC2, RDS, IAM, and SSM services enabled. The bootstrap script will spin this up and wait for LocalStack to be fully ready.
  3. Implement a lightweight local-state bootstrapping Terraform configuration under `bootstrap/` to deploy the S3 bucket (`terraform-state-bucket`) and DynamoDB table (`terraform-state-locks`) inside LocalStack.
  4. Author the main `backend.tf` configuration, specifying the LocalStack S3 endpoint, DynamoDB locking, and path rules.
* **Manual Verification Steps (Stop Phase):**
  - Run the bootstrap script and verify that it reports all tools present.
  - Run `awslocal s3 ls` to verify the state bucket exists in LocalStack.
  - Run `awslocal dynamodb list-tables` to verify the state lock table exists in LocalStack.
  - Run `terraform init` from the root directory and inspect the console output to confirm Terraform successfully configured the S3 backend pointing to LocalStack.
* **Git Actions:**
  - Commit all files created in Phase 1 along with `summaries/phase_1_summary.md`.

---

### Phase 2: Core Networking & Subnet Iteration (`modules/vpc`)
Implement the base VPC network architecture using dynamic loops to avoid HCL code duplication.

* **Tasks:**
  1. Define a network schema variable (`subnet_config`) mapping AZs to CIDR blocks for public, private app, and private data subnets.
  2. Use `for_each` to dynamically provision:
     - 1x VPC
     - 2x Public Subnets (across Multi-AZ)
     - 2x Private Application Subnets (across Multi-AZ)
     - 2x Private Data Subnets (across Multi-AZ)
  3. Configure Internet Gateway, NAT Gateways (conditional: 1 for dev to save resources, 2 for prod multi-AZ), and Route Tables routing public traffic and isolating private tiers.
* **Manual Verification Steps (Stop Phase):**
  - Execute `terraform plan` and verify that the resources are dynamically mapped without copy-pasted blocks.
  - Apply the configuration in both `dev` and `prod` workspaces.
  - Run `awslocal ec2 describe-vpcs` and `awslocal ec2 describe-subnets` to verify subnets are correctly mapped to their respective Availability Zones and route tables.
* **Git Actions:**
  - Commit all Phase 2 module files along with `summaries/phase_2_summary.md`.

---

### Phase 3: Security Groups & IAM Roles (`modules/security`)
Establish strict security perimeters and compile runtime access privileges.

* **Tasks:**
  1. Implement a security group module mapping inbound/outbound rules using `dynamic "ingress"` and `dynamic "egress"` blocks driven by variable objects.
  2. Define Security Group Chaining:
     - **ALB SG:** Allows port 80/443 from anywhere.
     - **Compute SG:** Allows port 3000 (Grafana) only from ALB SG.
     - **Database SG:** Allows port 5432 (PostgreSQL) or 3306 (MySQL) only from Compute SG.
  3. Create the IAM Role for EC2, establishing a trust relationship for `ec2.amazonaws.com`.
  4. Write the inline policy restricting permissions strictly to `ssm:GetParameters` and `ssm:GetParameter` for the database credential path.
* **Manual Verification Steps (Stop Phase):**
  - Run `terraform plan` and verify the security group rules are correctly linked by ID (no hardcoded CIDR blocks for database ingress).
  - Apply the configurations.
  - Query LocalStack with `awslocal ec2 describe-security-groups` and check that the Database Security Group references the Compute Security Group ID as its source.
  - Run `awslocal iam get-role-policy` to inspect the EC2 IAM policy, verifying it is scoped only to the SSM parameter namespace.
* **Git Actions:**
  - Commit all Phase 3 module files along with `summaries/phase_3_summary.md`.

---

### Phase 4: Database Tier & Secrets Lifecycle (`modules/database`)
Provision the relational database engine and populate secure parameters.

* **Tasks:**
  1. Use the `random_password` provider to generate a 24-character database master password.
  2. Create an SSM Parameter of type `SecureString` containing this generated password.
  3. Implement the workspace conditional database provisioning:
     - If `terraform.workspace == "prod"`, deploy `aws_db_instance.prod` (Multi-AZ = true, `prevent_destroy = true`).
     - If `terraform.workspace == "dev"`, deploy `aws_db_instance.dev` (Multi-AZ = false, `prevent_destroy = false`).
  4. Attach the Database Security Group.
* **Manual Verification Steps (Stop Phase):**
  - Apply the database modules.
  - Query LocalStack using `awslocal ssm get-parameter --name <parameter_path> --with-decryption` and verify the generated database password is encrypted/decrypted successfully.
  - Run `awslocal rds describe-db-instances` to inspect the deployed DB engine details, checking Multi-AZ configuration for the active workspace.
  - Test the `prevent_destroy` guardrail: in the `prod` workspace, attempt to run `terraform destroy -target=module.database.aws_db_instance.prod` and verify that Terraform blocks the operation.
* **Git Actions:**
  - Commit all Phase 4 module files along with `summaries/phase_4_summary.md`.

---

### Phase 5: Compute Tier & Observability Bootstrapping (`modules/compute`)
Provision the compute hosts, configure the load balancer, and bootstrap the Grafana container.

* **Tasks:**
  1. Create a `templatefile()` input shell script (`userdata.sh`) that:
     - Installs Docker and AWS CLI.
     - Fetches the database password from SSM Parameter Store.
     - Starts Grafana in Docker, configuring its database connection to point to the RDS instance.
  2. Implement workspace conditional compute provisioning:
     - `dev`: Standalone EC2 instance, no ALB.
     - `prod`: Launch Template + Auto Scaling Group (ASG) spans multi-AZ, fronted by an Application Load Balancer (ALB).
  3. Add `create_before_destroy = true` lifecycle rules to the Launch Template and ASG.
* **Manual Verification Steps (Stop Phase):**
  - Run `terraform plan` and check that the base64 user-data contains the correctly injected SSM parameter path, DB hostname, and DB name.
  - Apply the compute layer.
  - Run `awslocal ec2 describe-instances` to verify the EC2 instances are running.
  - Simulate a deployment change (e.g., modifying instance user-data or AMI tag) and check that `terraform apply` spins up the new instance(s) before destroying the old ones.
* **Git Actions:**
  - Commit all Phase 5 module files along with `summaries/phase_5_summary.md`.

---

### Phase 6: Code Quality, Linting & Observability Validation
Perform static analysis checks and test the end-to-end telemetry system.

* **Tasks:**
  1. Configure standard formatting checks: `terraform fmt -check`.
  2. Perform configuration linting with `tflint`.
  3. Scan the codebase using `checkov` or `tfsec` to confirm no security regression exists.
  4. Access the Grafana portal to verify persistent connectivity to the PostgreSQL/MySQL database tier.
* **Manual Verification Steps (Stop Phase):**
  - Run `terraform validate` and verify it returns a green status.
  - Check the output of static analyzers.
  - Run `curl -I http://localhost:<grafana-port>` or use a browser to inspect the Grafana login interface.
  - Query the Grafana status endpoint or fetch the database connections inside the container to confirm Grafana is successfully using the RDS postgres/mysql container backend.
* **Git Actions:**
  - Commit all Phase 6 module files along with `summaries/phase_6_summary.md`.

---

### Phase 7: End-to-End Verification & Documentation
Perform overall reviews and finalize submission deliverables.

* **Tasks:**
  1. Construct a comprehensive `README.md` including instructions to:
     - Run the `bootstrap.sh` script to verify toolchain presence and start LocalStack.
     - Initialize workspaces (`dev`/`prod`) and run Terraform commands.
     - Describe the security group design and lifecycle choices.
     - Detail the location of secrets inside the state file and how they would be secured in real AWS.
* **Manual Verification Steps (Stop Phase):**
  - Do a clean destruction and rebuild in both workspaces using the documentation steps to verify reproducibility.
* **Git Actions:**
  - Commit the final documentation along with `summaries/phase_7_summary.md`.
