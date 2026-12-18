# Week 8: Infrastructure as Code

## What this does
Rebuilds the Week 5 network (a VPC with two public subnets, two private subnets, an Internet Gateway and one NAT gateway) from code instead of the console wizard. `main.tf` uses the community `terraform-aws-modules/vpc/aws` module, so about 20 lines produce the VPC, subnets, route tables, gateways and associations.

Region is us-east-2, the only region my account's organization allows.

## plan, apply, destroy
- **`terraform plan`** compares the code with what Terraform's state says exists and prints exactly what it would create, change or destroy. Nothing happens in AWS. This is the safety check: read it before applying.
- **`terraform apply`** shows the same plan, asks for `yes`, then makes the real API calls and records every created resource in the state file.
- **`terraform destroy`** deletes everything recorded in state, in the right dependency order (the NAT gateway before its subnet, the subnets before the VPC). That ordering is what I had to do by hand in Week 5.

## Why state matters
`terraform.tfstate` is Terraform's memory: the mapping from each resource in the code to its real AWS ID. Without it, Terraform cannot tell "this VPC already exists, leave it" from "create a new one," and it cannot destroy anything. State can also contain sensitive values, which is why `.gitignore` keeps `*.tfstate` and `.terraform/` out of this public repo.

## Debug Lab 8.2: drift
If someone deletes or edits a Terraform-managed resource in the console, state no longer matches reality. `terraform plan` then tries to recreate something that is "missing" or fails on a conflict. Compare `terraform state list` with the console. If the resource still exists, `terraform import` brings it back under management; if it is really gone, `terraform state rm` drops the stale entry. Once a resource belongs to Terraform, every change goes through Terraform.

## Commands
```bash
cd week-08
terraform init
terraform plan
terraform apply      # type yes
terraform destroy    # type yes
```
