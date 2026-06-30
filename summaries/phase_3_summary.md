# Phase 3 Summary: Security Groups & IAM Roles

This document provides a technical summary and educational breakdown of **Phase 3: Security Groups & IAM Roles (`modules/security`)**.

---

## 1. What We Built & The Architecture

In this phase, we established strict firewall and permission boundaries to implement **Defense in Depth** and the **Principle of Least Privilege**.

### Security Group Chaining & IAM Boundary Diagram

```mermaid
graph TD
    User["User (Public Internet)"]
    
    subgraph VPC ["VPC Boundary"]
        subgraph PublicSubnet ["Public Subnet"]
            ALB_SG["ALB Security Group<br>(dev-alb-sg)"]
        end
        
        subgraph PrivateAppSubnet ["Private App Subnet"]
            Compute_SG["Compute Security Group<br>(dev-compute-sg)"]
            EC2["EC2 Compute Node<br>(Grafana Instance)"]
        end
        
        subgraph PrivateDataSubnet ["Private Data Subnet"]
            DB_SG["Database Security Group<br>(dev-database-sg)"]
            RDS[("PostgreSQL Database")]
        end
    end
    
    subgraph AWS_IAM ["IAM & SSM Parameter Store"]
        InstanceProfile["IAM Instance Profile<br>(dev-compute-profile)"]
        IAMRole["IAM Role<br>(dev-compute-role)"]
        IAMPolicy["SSM Read Policy<br>(dev-ssm-read-policy)"]
        SSM[("SSM Parameter Store<br>/dev/database/*")]
    end
    
    %% Traffic flow and chaining
    User -->|HTTP/HTTPS 80 and 443| ALB_SG
    ALB_SG -->|Port 3000| Compute_SG
    Compute_SG -->|Port 5432| DB_SG
    
    %% Node placement
    Compute_SG -.->|Protects| EC2
    DB_SG -.->|Protects| RDS
    
    %% IAM associations
    EC2 ===|Assumes| InstanceProfile
    InstanceProfile ===|Contains| IAMRole
    IAMRole ===|Attaches| IAMPolicy
    IAMPolicy -.->|Allows Read Access to| SSM
```

---

## 2. Core Concepts: Chaining and Least Privilege

### A. Security Group Chaining (Traffic flow segregation)
Traditionally, engineers might write security groups that allow traffic from a specific subnet IP block (e.g. `10.0.3.0/24`). However, this is a sub-optimal pattern:
* **The Problem:** If a malicious resource is somehow launched inside that subnet, it has immediate network access to your database.
* **The Solution (Chaining):** We reference the **Security Group ID** of the source instead of IP CIDR ranges. 
  * The ALB Security Group allows public traffic (`0.0.0.0/0`) on ports 80 and 443.
  * The Compute Security Group allows ingress on port 3000 **only if the traffic originates from a resource carrying the ALB Security Group**.
  * The Database Security Group allows ingress on port 5432 **only if the traffic originates from a resource carrying the Compute Security Group**.
* Even if an attacker launches a rogue resource inside the Private Application subnet, they cannot query the database because their resource does not carry the Compute Security Group signature!

### B. Least-Privilege IAM Policies (IAM Roles vs Instance Profiles)
EC2 instances cannot assume IAM roles directly. They require an intermediate container called an **IAM Instance Profile**:
1. **IAM Role (`aws_iam_role`):** Establishes a trust relationship allowing the EC2 service (`ec2.amazonaws.com`) to assume the role.
2. **IAM Policy (`aws_iam_policy`):** Specifies the exact API permissions. Instead of granting wide SSM permissions (`ssm:*`), we restricted it strictly to:
   * **Actions:** `ssm:GetParameter` and `ssm:GetParameters`.
   * **Resources:** `arn:aws:ssm:us-east-1:*:parameter/${var.environment}/database/*`.
   * This ensures that the Grafana compute server in `dev` can only read keys within `/dev/database/` and cannot see parameters belonging to `prod` or other apps.
3. **IAM Instance Profile (`aws_iam_instance_profile`):** The logical bridge that you attach to the EC2 configuration. At launch, the EC2 instance Queries metadata endpoints to fetch temporary credentials scoped to this role.

---

## 3. File Breakdown & Their Roles

### Inside the Module (`modules/security/`)
1. **`modules/security/variables.tf`:** Exposes the `vpc_id` and `environment` inputs so that security groups are created inside our custom VPC and tagged properly.
2. **`modules/security/main.tf`:** Declares the rules and resources:
   * Dynamic ingress/egress blocks driven by local rulesets.
   * Chained `security_groups = [...]` links.
   * Trust relationships and scoped SSM IAM policies.
3. **`modules/security/outputs.tf`:** Returns the security group IDs (`alb_sg_id`, `compute_sg_id`, `database_sg_id`) and the instance profile metadata back to the root orchestrator.

### Root Level
1. **`main.tf`:** Invokes the security module using outputs from the VPC module:
   ```hcl
   module "security" {
     source      = "./modules/security"
     vpc_id      = module.vpc.vpc_id
     environment = local.env
   }
   ```
2. **`outputs.tf`:** Exposes the security group IDs to the CLI terminal output, making validation query commands easy to execute.
