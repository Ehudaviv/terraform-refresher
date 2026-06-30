# Phase 4 Summary: Database Tier & Secrets Lifecycle

This document provides a technical summary and educational breakdown of **Phase 4: Database Tier & Secrets Lifecycle (`modules/database`)**.

---

## 1. What We Built & The Architecture

In this phase, we implemented database provisioning and secrets lifecycle management. We designed the configuration to be fully production-ready while implementing a local Docker fallback to accommodate LocalStack Community Edition limitations.

### Secrets Lifecycle & Database Integration Diagram

```mermaid
graph TD
    subgraph Provisioning ["Terraform Provisioning"]
        PasswordGen["random_password<br>(24 chars, safe characters)"]
        SSMParam["aws_ssm_parameter<br>(SecureString: /env/database/password)"]
        
        PasswordGen -->|populates| SSMParam
    end
    
    subgraph LocalStack ["LocalStack Emulator"]
        SSM_Store[("SSM Parameter Store")]
        SSMParam -->|deploys parameter to| SSM_Store
    end
    
    subgraph Local_Docker ["Local Development"]
        Postgres_DB[("PostgreSQL Container<br>(port 5432)")]
    end
    
    subgraph Prod_VPC ["Production VPC (AWS)"]
        subgraph SubnetGroup ["DB Subnet Group"]
            PrivateData1["Private Data Subnet 1"]
            PrivateData2["Private Data Subnet 2"]
        end
        RDS_Instance[("RDS PostgreSQL Instance<br>(Multi-AZ, prevent_destroy)")]
        
        SubnetGroup -.->|binds subnets to| RDS_Instance
    end

    %% Consumer connections
    SSM_Store -->|Credentials retrieved by| EC2_Grafana["Grafana Instance (Phase 5)"]
    EC2_Grafana -->|Connects locally to| Postgres_DB
    EC2_Grafana -->|Connects in prod to| RDS_Instance
```

---

## 2. Core Concepts & Educational Insights

### A. The HCL Lifecycle Limitation & Solution
In Terraform, the `lifecycle` configuration block (which controls guardrails like `prevent_destroy`) is evaluated **during the parsing phase**, before variables, locals, or workspace contexts are processed. 
* **The Constraint:** You cannot write dynamic configurations inside a lifecycle block (e.g. `prevent_destroy = terraform.workspace == "prod"` will fail compilation).
* **The Solution:** We declared **two separate resources** inside our database module:
  1. `aws_db_instance.dev`: Has a count of `1` when the environment is not production, and does **not** have `prevent_destroy = true`.
  2. `aws_db_instance.prod`: Has a count of `1` when the environment is production. This block contains `prevent_destroy = true` and `deletion_protection = true` inside the lifecycle settings, ensuring production databases cannot be accidentally deleted by running `terraform destroy`.

### B. Secrets Management via SSM Parameter Store
We avoided hardcoding database master passwords. Instead:
1. `random_password.db_password` generates a high-entropy 24-character password.
2. We restricted the characters to alphanumeric and safe characters (`_!#%^&*`) to avoid breaking database connection URIs (e.g., characters like `@` or `/` in passwords confuse connection strings).
3. The password is saved as a `SecureString` SSM parameter. In a production environment, this is encrypted using AWS KMS.
4. Compute instances (like our Grafana server in Phase 5) will fetch this password dynamically from SSM using their IAM role at startup, rather than packaging the credentials in the application image.

### C. Local Emulator Architecture Fallback
LocalStack Community Edition does not support the RDS emulated API (it is a paid Pro feature). To ensure our workspace can be created, validated, and tested locally, we:
* Introduced `skip_rds = true` as a default parameter for local runs.
* Conditionally set the database subnet group and instances count to `0` when `skip_rds` is active.
* Run a standard PostgreSQL container inside our Docker host to act as our local database.
* Return `localhost:5432` from the module's `db_endpoint` output when `skip_rds` is true, ensuring smooth integration with downstream modules.

---

## 3. File Breakdown & Their Roles

### Inside the Module (`modules/database/`)
1. **`modules/database/variables.tf`:** Configures database credentials, VPC subnet mapping inputs, and the `skip_rds` feature toggle.
2. **`modules/database/main.tf`:** Implements password generation, SSM parameter registration, DB Subnet Group, and the conditional `dev` vs `prod` database instances.
3. **`modules/database/outputs.tf`:** Exposes the connection parameters using HCL's `one(concat(...))` function, which elegantly merges the properties of the conditional `dev` and `prod` database instances.

### Root Level
1. **`variables.tf`:** Declares the `skip_rds` variable, enabling users to toggle local database emulation.
2. **`main.tf`:** Instantiates the database module using outputs from the VPC and security modules.
3. **`outputs.tf`:** Bubbles up `db_endpoint` and `ssm_password_path` to the terminal logs.
