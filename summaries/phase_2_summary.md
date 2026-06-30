# Phase 2 Summary: Core Networking & Subnet Iteration

This document provides a technical summary and educational breakdown of **Phase 2: Core Networking & Subnet Iteration (`modules/vpc`)**.

---

## 1. What We Built & The Architecture

In this phase, we established a production-grade, highly available network topology using a single modular structure that adapts dynamically to the active workspace (`dev` vs `prod`).

### VPC Architecture Diagram

```mermaid
graph LR
    subgraph VPC ["VPC (10.0.0.0/16)"]
        subgraph AZ_A ["us-east-1a"]
            subgraph Subnet_Pub1 ["Public Subnet 1"]
                NAT_GW1["NAT Gateway 1<br>10.0.1.0/24"]
            end
            
            subgraph Subnet_App1 ["Private App Subnet 1"]
                EC2_1["Grafana Instance<br>10.0.3.0/24<br>(Future Phase 5)"]
            end
            
            subgraph Subnet_Data1 ["Private Data Subnet 1"]
                DB1[("PostgreSQL DB 1<br>10.0.5.0/24<br>(Future Phase 4)")]
            end
        end
        
        subgraph AZ_B ["us-east-1b"]
            subgraph Subnet_Pub2 ["Public Subnet 2"]
                NAT_GW2["NAT Gateway 2<br>10.0.2.0/24<br>(prod only)"]
            end
            
            subgraph Subnet_App2 ["Private App Subnet 2"]
                EC2_2["Grafana Instance<br>10.0.4.0/24<br>(Future Phase 5)"]
            end
            
            subgraph Subnet_Data2 ["Private Data Subnet 2"]
                DB2[("PostgreSQL DB 2<br>10.0.6.0/24<br>(Future Phase 4)")]
            end
        end

        IGW["Internet Gateway (IGW)"]
    end
    
    Internet(["Public Internet"])
    
    %% IGW routing
    IGW <--> Internet
    
    %% Public routing
    Subnet_Pub1 --> IGW
    Subnet_Pub2 --> IGW
    
    %% NAT to Public bindings
    NAT_GW1 -.-> Subnet_Pub1
    NAT_GW2 -.-> Subnet_Pub2
    
    %% Private App Routing
    Subnet_App1 -->|Route 0.0.0.0/0| NAT_GW1
    
    %% Workspace dependent private routing
    Subnet_App2 -->|Route 0.0.0.0/0 - dev| NAT_GW1
    Subnet_App2 -->|Route 0.0.0.0/0 - prod| NAT_GW2
    
    %% Styling
    classDef public fill:#d4edda,stroke:#28a745,stroke-width:2px;
    classDef private fill:#fff3cd,stroke:#ffc107,stroke-width:2px;
    classDef isolated fill:#f8d7da,stroke:#dc3545,stroke-width:2px;
    
    class Subnet_Pub1,Subnet_Pub2 public;
    class Subnet_App1,Subnet_App2 private;
    class Subnet_Data1,Subnet_Data2 isolated;
```


---


## 2. File Breakdown & Their Roles

We introduced modular separation to keep the codebase maintainable and reusable.

### Inside the Module (`modules/vpc/`)
1. **`modules/vpc/variables.tf`:** Declares the parameters the VPC module needs to run. It functions as a **contract** or API definition. Any value passed here is scope-isolated to this module.
2. **`modules/vpc/main.tf`:** Contains the resource blocks. It processes the module variables to create the VPC, subnets, route tables, gateway endpoints, and routing associations.
3. **`modules/vpc/outputs.tf`:** Defines what data the module exposes back to the caller. Submodules are isolated, so if another module (like the database module) needs the subnet IDs, they must be explicitly returned here.

### In the Root Directory
1. **`variables.tf` (Root):** Defines inputs that the operator can configure. It includes our **custom validation block** ensuring the `environment_type` can only be set to `development` or `production`.
2. **`main.tf` (Root):** The orchestrator. It calls the VPC module and maps variables. It contains the LocalStack provider endpoint definitions.
3. **`outputs.tf` (Root):** Exposes the final VPC and subnet IDs to the operator terminal at the end of a `terraform apply`.

---

## 3. Why are Variables and Outputs in Both Root and Module?

Think of Terraform modules as **functions in programming**:

* **Module `variables.tf` = Function Arguments:** These are the inputs the function needs to do its work.
* **Module `main.tf` = Function Body:** This is the internal code logic.
* **Module `outputs.tf` = Return Values:** The return statement exposing results.
* **Root `variables.tf` = Terminal Inputs:** Arguments passed to the executable script.
* **Root `main.tf` = Invocation:** Calling the function and passing variables:
  ```text
  vpc_module(cidr=var.vpc_cidr, env=local.env)
  ```
* **Root `outputs.tf` = Standard Out:** Printing the return values onto the user's console screen.

By decoupling the module's inputs from the root inputs, the VPC module remains generic. It can be reuse in different projects by simply passing different variables to it.

---

## 4. Advanced HCL Logic (The Implementation Details)

To completely avoid copy-pasting resource blocks (e.g., declaring 6 subnets manually), we implemented dynamic HCL logic:

### A. Subnet Iteration via `for_each`
Instead of copying `aws_subnet` blocks, we iterate over a map of subnet configurations:
```hcl
resource "aws_subnet" "subnets" {
  for_each = var.subnet_config

  vpc_id            = aws_vpc.main.id
  cidr_block        = each.value.cidr_block
  availability_zone = each.value.availability_zone
  # ...
}
```
This single block generates all public and private subnets, tagging them appropriately using the map keys.

### B. Dynamic NAT Gateway Strategy
NAT Gateways cost money in real cloud environments (and consume compute resources in emulated environments). We designed our script to dynamically scale based on the workspace environment:
```hcl
locals {
  # Sort subnets by type for mapping ease
  public_subnets = { for k, v in aws_subnet.subnets : k => v if v.tags["Type"] == "public" }

  # NAT Strategy:
  # In production: Provision 1 NAT Gateway per AZ (2 total) to ensure Multi-AZ High Availability.
  # In development: Provision only 1 NAT Gateway total to minimize costs.
  nat_gateway_keys = var.environment == "prod" ? keys(local.public_subnets) : slice(keys(local.public_subnets), 0, 1)
}
```
We then feed `local.nat_gateway_keys` using `for_each` into the Elastic IP (`aws_eip`) and NAT Gateway (`aws_nat_gateway`) resources. This creates 1 gateway in `dev` and 2 gateways in `prod` automatically.

### C. Intelligent Routing Associations
In `prod`, we want private subnets to route through the NAT Gateway residing in their **same Availability Zone** (to avoid cross-AZ latency charges and maintain fault isolation). In `dev`, all private subnets must share our single NAT Gateway. We achieved this via a ternary lookup mapping:
```hcl
private_app_rt_association = {
  for k, v in local.private_app_subnets : k => (
    var.environment == "prod" ?
    # Prod: Find public subnet in the same AZ
    [for pk, pv in local.public_subnets : pk if pv.availability_zone == v.availability_zone][0] :
    # Dev: Default to first public subnet (holds the single NAT Gateway)
    local.nat_gateway_keys[0]
  )
}
```
This map is passed to `aws_route_table_association.private_app`, routing the subnets dynamically based on the active workspace.

#### Cost & Architecture Trade-offs: Cross-AZ Routing
* **In Dev:** Traffic from `private_app_2` (in `us-east-1b`) routes to the NAT Gateway in `us-east-1a`. In real AWS, this cross-AZ transit incurs data transfer charges ($0.01 per GB in each direction). However, since running a NAT Gateway costs ~$32/month flat rate (plus data processing fees), running a *second* NAT Gateway in `dev` is financially wasteful compared to paying pennies for minor developer cross-AZ traffic. 
* **In Prod:** High Availability (HA) and zero cross-AZ data transfer fees are the priority. We deploy 2 NAT Gateways. Traffic is routed strictly within the same Availability Zone.

### D. Private Data Subnet Isolation (The Database Tier)
Our database subnets (`private_data_1` and `private_data_2`) are completely isolated.
* **No Outbound Routes:** Unlike the private application subnets, the database subnets do not have a route to `0.0.0.0/0` via a NAT Gateway. A database engine has no operational need to initiate outbound connections to the internet, so removing the route completely closes a major vector for data exfiltration and automated attacks.
* **Target Integration:** In a future phase (Phase 4), we will deploy our RDS PostgreSQL instance into these subnets. The database will only receive inbound connections on port 5432 from compute nodes residing in the Private Application Subnets.

---

## 5. LocalStack Customization: Provider Version Pinning

AWS recently introduced a new EC2 API endpoint `DescribeAddressesAttribute` for managing IPAM and reverse DNS features on Elastic IP (EIP) allocations. 
* Newer versions of the Terraform AWS provider (v5.46.0 and above) automatically attempt to invoke this API during `plan` and `apply` phases when creating `aws_eip` resources.
* Because LocalStack v3.4.0 runs on a mock engine that does not yet support this recent AWS API endpoint, the operation originally returned a `501 Not Implemented` error, crashing the deploy.
* **The Solution:** We pinned the AWS provider version inside `main.tf` and `bootstrap/provider.tf` to `5.45.0` (released right before this API was integrated into the provider). This prevents the provider from attempting the unsupported call, ensuring flawless LocalStack compatibility.
