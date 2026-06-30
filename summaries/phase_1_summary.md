# Phase 1 Summary: LocalStack & S3 Backend Bootstrapping

This document provides a technical summary and architectural analysis of **Phase 1: LocalStack & S3 Backend Bootstrapping**. 

---

## 1. Created Files & Directory Structure

Here is a breakdown of every file created in this phase, what it builds, and how they connect:

```text
.
├── bootstrap.sh              # Orchestrates local tool checks, starts LocalStack, deploys backend, configures workspaces
├── docker-compose.yml        # Configures LocalStack containers with required emulated AWS services
├── backend.tf                # Roots main configuration to the S3/DynamoDB remote state backend
├── main.tf                   # Declares the base AWS provider configured with LocalStack endpoints
├── bootstrap/                # Lightweight Terraform configuration to build the state infrastructure
│   ├── main.tf               # Provisions the S3 Bucket and DynamoDB Table inside LocalStack
│   └── provider.tf           # Defines the AWS provider targeting LocalStack (local state only)
└── summaries/
    └── phase_1_summary.md    # [This File] Educational log and design journal
```

### File Details & Connection Flow

#### A. `docker-compose.yml`
* **What it does:** Starts the LocalStack emulator on port `4566`. It maps the host directory `localstack_data` for persistence, enables the necessary services (`s3, dynamodb, ec2, rds, iam, ssm`), and exposes the required port ranges.
* **Connection:** It acts as our emulated cloud infrastructure. Every AWS CLI command and Terraform provider mapping references port `4566` as their target endpoint.

#### B. `bootstrap/provider.tf` & `bootstrap/main.tf` (The Bootstrap Folder)
* **What they do:** A minimal Terraform setup. `provider.tf` configures the S3 and DynamoDB service endpoints to point to LocalStack, bypassing credential validation. `main.tf` creates the S3 bucket (`terraform-state-bucket` with versioning enabled) and the DynamoDB locking table (`terraform-state-locks` using `LockID` as the primary key).
* **Connection:** This is run using **local state** (`terraform.tfstate` is generated inside the `bootstrap/` folder itself). This folder has no connection to the root backend; its sole purpose is to build the backend infrastructure.

#### C. `backend.tf` & `main.tf` (Root Workspace)
* **What they do:**
  * `backend.tf` tells the root workspace to store its state file remotely in the S3 bucket `terraform-state-bucket` and lock updates using the `terraform-state-locks` DynamoDB table. It specifies S3 path-style addressing (`use_path_style = true`) to prevent WSL/DNS resolution issues with wildcard local subdomains (e.g. `bucket.localhost`).
  * `main.tf` defines the AWS provider used by the root modules. It routes all required AWS services (VPC, EC2, RDS, IAM, SSM, ASG, ALB) to the LocalStack gateway.
* **Connection:** When you run `terraform init` in the root folder, Terraform reads `backend.tf`, logs into the S3 bucket emulated inside LocalStack, and maps state tracking there.

#### D. `bootstrap.sh`
* **What it does:** Orchestrates the entire lifecycle:
  1. Validates that local toolchains (`docker`, `terraform`, `aws`, `git`) exist.
  2. Launches LocalStack and polls the health endpoint (`_localstack/health`) until S3 is ready.
  3. Configures local `~/.aws` configuration profiles.
  4. Automatically runs `terraform -chdir=bootstrap init && apply` to build the state bucket and lock table.
  5. Initializes the root backend (`terraform init`) and provisions the `dev` and `prod` workspaces.

---

## 2. Core Concepts: The "Chicken-and-Egg" Bootstrap Problem

### Why do we need a separate `bootstrap/` folder?
In Terraform, you cannot store your state file in a remote S3 bucket before that bucket exists. If you try to run `terraform init` with a backend block referencing `terraform-state-bucket` before creating it, the command will crash because the bucket cannot be reached.

To break this loop, we isolate the creation of the S3 bucket and DynamoDB table. We place their HCL code inside a standalone `bootstrap/` folder. This configuration runs on **local state** (`local.tfstate` is saved locally on disk inside the `bootstrap` folder). Once the remote resources are live, our root folder can successfully initialize using the newly created S3 bucket.

### How is this handled in real Production Environments?
In a real enterprise setting, you handle this using one of three patterns:
1. **Manual Bootstrapping:** The S3 bucket and DynamoDB table are created once manually via the AWS Console or AWS CLI by an administrator, and then hardcoded into the backend configurations.
2. **Dedicated Tooling / Automation Accounts:** A core landing-zone account runs a root pipeline (e.g., via AWS Organizations, Control Tower, or a separate Terraform account) that provisions backend state resources for downstream development teams.
3. **Terragrunt / Wrapper Scripts:** Tools like Terragrunt automatically check if the remote state bucket exists during execution. If not, they invoke the AWS APIs to auto-create the S3 bucket and DynamoDB table before starting the main HCL apply.

---

## 3. Deep Dive: State Storage & Locking Mechanisms

### How does Terraform connect to S3 state?
When you write the `backend "s3"` block:
1. Terraform connects to the S3 endpoint and downloads the state file (a JSON file containing the actual resources and metadata metadata).
2. For workspace environments, the state file is segmented. Instead of `state/terraform.tfstate`, Terraform writes state to:
   `env:/<workspace_name>/state/terraform.tfstate`
   This isolates the resource map of `dev` from `prod`.

### How does state locking work with DynamoDB?
To prevent two operators from running `terraform apply` concurrently (which causes race conditions and state corruption), Terraform locks the state file during changes:
1. When you run `terraform plan` or `apply`, Terraform automatically writes an item to the DynamoDB table.
2. The item has a primary key `LockID` matching the path of your state file (e.g., `terraform-state-bucket/state/terraform.tfstate-md5`).
3. If another operator runs `terraform apply`, their Terraform binary queries the DynamoDB table, notices a lock item exists, and exits with a `State Lock Error`.
4. Once your apply completes, Terraform deletes the item from DynamoDB, releasing the lock.

---

## 4. How to Inspect State in LocalStack

Because state files are stored as objects in the emulated S3 bucket, we can fetch them using S3 API calls or native Terraform tooling.

### Method A: Using Native Terraform (Recommended)
You can retrieve the current state file of your active workspace directly using:
```bash
terraform state pull
```
This queries the backend, downloads the JSON state block, and prints it in clear text to stdout.

### Method B: Querying LocalStack S3 Directly
If you want to bypass Terraform and verify the exact file stored inside LocalStack:

#### 1. List files in the S3 bucket:
```bash
aws --endpoint-url=http://localhost:4566 --profile localstack s3 ls --recursive s3://terraform-state-bucket
```
*Expected Output:*
```text
2026-06-29 23:22:04         86 env:/dev/state/terraform.tfstate
2026-06-29 23:22:04         86 env:/prod/state/terraform.tfstate
```

#### 2. Download and read the state contents:
For the active `dev` workspace, run:
```bash
aws --endpoint-url=http://localhost:4566 --profile localstack s3api get-object \
  --bucket terraform-state-bucket \
  --key env:/dev/state/terraform.tfstate \
  dev_state.json

cat dev_state.json
```
*(At this stage, because we have not applied any infrastructure resources yet, the JSON will only contain minimal workspace metadata).*
