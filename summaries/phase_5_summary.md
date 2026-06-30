# Phase 5 Summary: Compute Tier & Observability Bootstrapping

This document provides a technical summary and educational breakdown of **Phase 5: Compute Tier & Observability Bootstrapping (`modules/compute`)**.

---

## 1. What We Built & The Architecture

In this phase, we implemented our compute infrastructure. We configured it to dynamically adapt between a simplified single-instance architecture (for cost-efficiency and local emulator compatibility) and a production-grade, highly available, auto-scaling compute topology.

### Network Traffic and Deployment Flows

```mermaid
graph TD
    subgraph LocalStack_Dev_Flow ["Development Flow (skip_compute_ha = true)"]
        User_Dev["Developer / Client"]
        EC2_Dev["Standalone EC2 Instance<br>(dev-compute-instance)"]
        Postgres_Dev[("PostgreSQL Database<br>(Local Container)")]
        
        User_Dev -->|Port 3000| EC2_Dev
        EC2_Dev -->|Port 5432| Postgres_Dev
    end
    
    subgraph Production_Flow ["Production Flow (skip_compute_ha = false)"]
        User_Prod["Public Client"]
        ALB["Application Load Balancer<br>(prod-alb)"]
        
        subgraph ASG_Group ["Auto Scaling Group (min: 2, max: 5)"]
            EC2_Prod1["Grafana Node 1<br>(prod-asg-instance)"]
            EC2_Prod2["Grafana Node 2<br>(prod-asg-instance)"]
        end
        
        RDS_Prod[("RDS PostgreSQL Database<br>(Multi-AZ)")]
        
        User_Prod -->|Port 80 and 443| ALB
        ALB -->|Port 3000| EC2_Prod1
        ALB -->|Port 3000| EC2_Prod2
        EC2_Prod1 -->|Port 5432| RDS_Prod
        EC2_Prod2 -->|Port 5432| RDS_Prod
    end
```

---

## 2. Core Concepts & Educational Insights

### A. Dynamic User-Data Templating
Instead of hardcoding environment values or credentials, we used Terraform's `templatefile()` function to parse our shell script at runtime.
* The script acts as an initial bootstrap hook: installing Docker, fetching the database master password from SSM Parameter Store using the Instance Profile credentials, and starting Grafana inside a container.
* By pulling the password at startup via the AWS CLI (`aws ssm get-parameter`), we keep secrets out of our code repositories and machine images.

### B. High Availability Compute Architecture (Production)
In the production workspace, we configure a multi-layered hosting strategy:
1. **Application Load Balancer (ALB):** Resides in our public subnets. It handles public traffic (SSL termination/HTTP requests) and acts as the entry gateway.
2. **Launch Template:** Defines our EC2 blueprint. It sets the AMI, `t3.micro` instance size, security group configurations, and base64-encodes the bootstrapping script.
3. **Auto Scaling Group (ASG):** References the Launch Template. It automatically spawns between 2 and 5 instances across our private application subnets. By distributing instances across multiple Availability Zones, we maintain resilience against zone outages.

### C. Zero-Downtime Rolling Deployments
Updating user-data, changing the AMI, or altering security rules normally forces a replacement of the EC2 instances. If instances are destroyed before replacements are ready, users experience downtime.
* **The Solution:** We configured `create_before_destroy = true` inside the Launch Template and Auto Scaling Group lifecycle rules.
* When a configuration changes, Terraform first spawns the new instances and registers them with the ALB Target Group.
* Only after the new instances pass health checks (`/api/health`) does the Auto Scaling Group terminate the old, stale instances, ensuring zero downtime.

### D. Local Emulation Bypass
Because LocalStack Community Edition does not emulate ALB (`elasticloadbalancing`) or ASG (`autoscaling`) services, we introduced the `skip_compute_ha` toggle.
* When `skip_compute_ha = true` (default in local workspace), we deploy a standalone EC2 host (`aws_instance`) directly inside the private application subnet.
* This keeps local development fully functional while keeping the production templates 100% intact.

---

## 3. File Breakdown & Their Roles

### Inside the Module (`modules/compute/`)
1. **`modules/compute/variables.tf`:** Configures compute sizing, network placements, target security groups, IAM profile definitions, and the LocalStack HA skip toggle.
2. **`modules/compute/userdata.sh`:** The bootstrapping shell script executed by instances at boot.
3. **`modules/compute/main.tf`:** Declares the standalone `aws_instance`, Launch Template, ASG, ALB, Target Group, and Listeners.
4. **`modules/compute/outputs.tf`:** Exports the unified `grafana_url` and ALB DNS endpoints.

### Root Level
1. **`variables.tf`:** Declares the root `skip_compute_ha` variable.
2. **`main.tf`:** Calls the compute module, routing inputs from VPC, security, and database outputs.
3. **`outputs.tf`:** Exposes the final `grafana_url` endpoint to the console.
