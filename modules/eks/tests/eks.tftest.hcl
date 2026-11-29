mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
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

variables {
  cluster_name = "demo-eks"
  vpc_id       = "vpc-0123456789abcdef0"
  subnet_ids   = ["subnet-a", "subnet-b", "subnet-c"]
}

run "secure_defaults" {
  command = plan

  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_private_access && !aws_eks_cluster.this.vpc_config[0].endpoint_public_access
    error_message = "API endpoint should be private only by default"
  }

  assert {
    condition     = aws_eks_cluster.this.access_config[0].authentication_mode == "API"
    error_message = "access entries need API authentication mode"
  }

  assert {
    condition     = contains(aws_eks_cluster.this.encryption_config[0].resources, "secrets")
    error_message = "secrets encryption missing"
  }

  assert {
    condition     = aws_kms_key.secrets.enable_key_rotation
    error_message = "KMS key rotation must be on"
  }

  assert {
    condition     = length(aws_eks_cluster.this.enabled_cluster_log_types) == 5
    error_message = "all five control plane log types expected"
  }

  assert {
    condition     = aws_cloudwatch_log_group.cluster.name == "/aws/eks/demo-eks/cluster" && aws_cloudwatch_log_group.cluster.retention_in_days == 90
    error_message = "log group name or retention wrong"
  }
}

run "control_plane_uses_dedicated_subnets" {
  command = plan

  variables {
    control_plane_subnet_ids = ["subnet-x", "subnet-y"]
  }

  assert {
    condition     = length(aws_eks_cluster.this.vpc_config[0].subnet_ids) == 2
    error_message = "control plane should use the dedicated subnets"
  }

  assert {
    condition     = length(aws_eks_node_group.system.subnet_ids) == 3
    error_message = "nodes should stay on the private subnets"
  }
}

run "system_node_group_is_tainted" {
  command = plan

  assert {
    condition     = one([for t in aws_eks_node_group.system.taint : t.key]) == "CriticalAddonsOnly"
    error_message = "system nodes must carry the CriticalAddonsOnly taint"
  }

  assert {
    condition     = aws_eks_node_group.system.scaling_config[0].min_size == 2
    error_message = "two system nodes minimum"
  }
}

run "addons_default" {
  command = plan

  assert {
    condition     = length(aws_eks_addon.this) == 4 && contains(keys(aws_eks_addon.this), "eks-pod-identity-agent")
    error_message = "default add-ons missing"
  }
}

run "public_endpoint_with_cidrs" {
  command = plan

  variables {
    endpoint_public_access = true
    public_access_cidrs    = ["203.0.113.0/24"]
  }

  assert {
    condition     = one(aws_eks_cluster.this.vpc_config[0].public_access_cidrs) == "203.0.113.0/24"
    error_message = "public CIDR allow-list not applied"
  }
}

run "access_entries_create_association" {
  command = plan

  variables {
    access_entries = {
      admin = {
        principal_arn = "arn:aws:iam::123456789012:role/admin"
        policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
      }
      dev = {
        principal_arn     = "arn:aws:iam::123456789012:role/dev"
        policy_arn        = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"
        access_scope_type = "namespace"
        namespaces        = ["apps"]
      }
    }
  }

  assert {
    condition     = length(aws_eks_access_entry.this) == 2 && length(aws_eks_access_policy_association.this) == 2
    error_message = "expected an entry and an association per principal"
  }

  assert {
    condition     = aws_eks_access_policy_association.this["dev"].access_scope[0].type == "namespace"
    error_message = "dev should be namespace scoped"
  }
}

run "oidc_provider_uses_sts_audience" {
  command = plan

  assert {
    condition     = contains(aws_iam_openid_connect_provider.this.client_id_list, "sts.amazonaws.com")
    error_message = "OIDC provider needs the sts.amazonaws.com client id"
  }
}

run "rejects_both_endpoints_off" {
  command = plan

  variables {
    endpoint_private_access = false
    endpoint_public_access  = false
  }

  expect_failures = [aws_eks_cluster.this]
}

run "rejects_single_subnet" {
  command = plan

  variables {
    subnet_ids = ["subnet-a"]
  }

  expect_failures = [var.subnet_ids]
}

run "rejects_bad_version" {
  command = plan

  variables {
    kubernetes_version = "latest"
  }

  expect_failures = [var.kubernetes_version]
}

run "rejects_one_system_node" {
  command = plan

  variables {
    system_node_group = { min_size = 1, desired_size = 1, max_size = 2 }
  }

  expect_failures = [var.system_node_group]
}

run "rejects_unknown_log_type" {
  command = plan

  variables {
    enabled_log_types = ["everything"]
  }

  expect_failures = [var.enabled_log_types]
}

run "rejects_namespace_scope_without_namespaces" {
  command = plan

  variables {
    access_entries = {
      dev = {
        principal_arn     = "arn:aws:iam::123456789012:role/dev"
        policy_arn        = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSViewPolicy"
        access_scope_type = "namespace"
      }
    }
  }

  expect_failures = [var.access_entries]
}
