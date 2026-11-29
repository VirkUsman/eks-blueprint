mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c", "us-east-1d"]
    }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { name = "us-east-1", region = "us-east-1" }
  }
  mock_resource "aws_eks_cluster" {
    defaults = {
      endpoint = "https://ABCDEF.gr7.us-east-1.eks.amazonaws.com"
      identity = [{
        oidc = [{ issuer = "https://oidc.eks.us-east-1.amazonaws.com/id/ABCDEF" }]
      }]
      certificate_authority = [{ data = "Zm9v" }]
      vpc_config = [{
        cluster_security_group_id = "sg-0123456789abcdef0"
      }]
    }
  }
}

run "stack_wires_together" {
  command = plan

  variables {
    admin_role_arns = ["arn:aws:iam::123456789012:role/platform-admin"]
  }

  assert {
    condition     = length(module.vpc.private_subnet_ids) == 3
    error_message = "VPC should hand three private subnets to EKS"
  }

  assert {
    condition     = join(",", module.eks.access_entry_keys) == "admin-0"
    error_message = "admin role should become an access entry"
  }

  assert {
    condition     = module.karpenter.queue_name == "blueprint"
    error_message = "queue should be named after the cluster"
  }
}

run "external_dns_trust_names_its_service_account" {
  command = plan

  assert {
    condition     = module.external_dns_irsa.subjects[0] == "system:serviceaccount:external-dns:external-dns"
    error_message = "unexpected IRSA subject"
  }
}

run "dev_defaults_use_one_nat" {
  command = plan

  assert {
    condition     = length(module.vpc.nat_gateway_ids) == 1
    error_message = "example default is a single NAT gateway"
  }
}

run "production_nat_per_az" {
  command = plan

  variables {
    nat_strategy = "per_az"
  }

  assert {
    condition     = length(module.vpc.nat_gateway_ids) == 3
    error_message = "per_az should give one NAT per zone"
  }
}
