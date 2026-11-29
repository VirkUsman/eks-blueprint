mock_provider "aws" {
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_data "aws_caller_identity" {
    defaults = { account_id = "123456789012" }
  }
  mock_data "aws_region" {
    defaults = { name = "us-east-1", region = "us-east-1" }
  }
}

# Computed ARNs are unknown at plan time; pin them so policy documents can be inspected.
override_resource {
  target          = aws_sqs_queue.interruption
  override_during = plan
  values = {
    arn = "arn:aws:sqs:us-east-1:123456789012:demo-eks"
    url = "https://sqs.us-east-1.amazonaws.com/123456789012/demo-eks"
  }
}

override_resource {
  target          = aws_iam_role.node
  override_during = plan
  values = {
    arn = "arn:aws:iam::123456789012:role/demo-eks-karpenter-node"
  }
}

variables {
  cluster_name              = "demo-eks"
  cluster_security_group_id = "sg-0123456789abcdef0"
}

run "pod_identity_is_default" {
  command = plan

  assert {
    condition     = length(aws_eks_pod_identity_association.controller) == 1 && length(module.irsa) == 0
    error_message = "pod identity association expected, no IRSA module"
  }

  assert {
    condition     = jsondecode(aws_iam_role.pod_identity[0].assume_role_policy).Statement[0].Principal.Service == "pods.eks.amazonaws.com"
    error_message = "pod identity trust must name pods.eks.amazonaws.com"
  }

  assert {
    condition     = aws_eks_pod_identity_association.controller[0].namespace == "kube-system" && aws_eks_pod_identity_association.controller[0].service_account == "karpenter"
    error_message = "association should bind kube-system/karpenter"
  }
}

run "irsa_mode_pins_service_account" {
  command = plan

  variables {
    auth_mode         = "irsa"
    oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/ABCDEF"
    oidc_provider_url = "oidc.eks.us-east-1.amazonaws.com/id/ABCDEF"
    namespace         = "karpenter"
  }

  assert {
    condition     = length(module.irsa) == 1 && length(aws_eks_pod_identity_association.controller) == 0
    error_message = "IRSA module expected, no pod identity"
  }

  assert {
    condition     = module.irsa[0].subjects[0] == "system:serviceaccount:karpenter:karpenter"
    error_message = "IRSA subject should be the karpenter service account"
  }
}

run "irsa_without_oidc_inputs_fails" {
  command = plan

  variables {
    auth_mode = "irsa"
  }

  expect_failures = [terraform_data.auth_inputs]
}

run "node_role_and_access_entry" {
  command = plan

  assert {
    condition     = aws_iam_role.node.name == "demo-eks-karpenter-node"
    error_message = "unexpected node role name"
  }

  assert {
    condition     = aws_eks_access_entry.node.type == "EC2_LINUX"
    error_message = "node role needs an EC2_LINUX access entry"
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.node) == 4
    error_message = "four node policies expected"
  }

  assert {
    condition     = jsondecode(aws_iam_role.node.assume_role_policy).Statement[0].Principal.Service == "ec2.amazonaws.com"
    error_message = "node role must trust EC2"
  }
}

run "interruption_queue_and_rules" {
  command = plan

  assert {
    condition     = aws_sqs_queue.interruption.name == "demo-eks" && aws_sqs_queue.interruption.sqs_managed_sse_enabled
    error_message = "queue name or encryption wrong"
  }

  assert {
    condition     = length(aws_cloudwatch_event_rule.interruption) == 4 && length(aws_cloudwatch_event_target.interruption) == 4
    error_message = "four rules and targets expected"
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.interruption["spot_interruption"].event_pattern)["detail-type"][0] == "EC2 Spot Instance Interruption Warning"
    error_message = "spot rule pattern wrong"
  }

  assert {
    condition     = jsondecode(aws_cloudwatch_event_rule.interruption["health"].event_pattern).source[0] == "aws.health"
    error_message = "health rule should listen to aws.health"
  }
}

run "controller_policy_is_scoped_to_cluster" {
  command = plan

  assert {
    condition     = length([for s in jsondecode(aws_iam_policy.controller.policy).Statement : s if s.Sid == "AllowScopedDeletion"]) == 1
    error_message = "scoped deletion statement missing"
  }

  assert {
    condition     = jsondecode(aws_iam_policy.controller.policy).Statement[5].Condition.StringEquals["aws:ResourceTag/kubernetes.io/cluster/demo-eks"] == "owned"
    error_message = "deletion must be limited to nodes owned by this cluster"
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_policy.controller.policy).Statement : s.Resource if s.Sid == "AllowAPIServerEndpointDiscovery"]) == "arn:aws:eks:us-east-1:123456789012:cluster/demo-eks"
    error_message = "eks:DescribeCluster must target this cluster only"
  }
}

run "controller_policy_matches_upstream_v1" {
  command = plan

  assert {
    condition     = contains(one([for s in jsondecode(aws_iam_policy.controller.policy).Statement : s.Action if s.Sid == "AllowScopedDeletion"]), "ec2:RebootInstances")
    error_message = "upstream allows RebootInstances on owned instances"
  }

  assert {
    condition     = length(setintersection(one([for s in jsondecode(aws_iam_policy.controller.policy).Statement : s.Resource if s.Sid == "AllowScopedEC2InstanceAccessActions"]), ["arn:aws:ec2:us-east-1:*:capacity-reservation/*", "arn:aws:ec2:us-east-1:*:placement-group/*"])) == 2
    error_message = "capacity-reservation and placement-group must be launchable"
  }

  assert {
    condition     = toset(one([for s in jsondecode(aws_iam_policy.controller.policy).Statement : s.Condition if s.Sid == "AllowScopedResourceTagging"])["ForAllValues:StringEquals"]["aws:TagKeys"]) == toset(["eks:eks-cluster-name", "karpenter.sh/nodeclaim", "Name"])
    error_message = "tagging of existing instances must be limited to three tag keys"
  }

  assert {
    condition     = one([for s in jsondecode(aws_iam_policy.controller.policy).Statement : s.Action if s.Sid == "AllowZonalShiftStatusReadOnly"]) == "arc-zonal-shift:GetManagedResource"
    error_message = "zonal shift read statement missing"
  }

  assert {
    condition     = length([for s in jsondecode(aws_iam_policy.controller.policy).Statement : s if s.Sid == "AllowUnscopedInstanceProfileListAction"]) == 1
    error_message = "iam:ListInstanceProfiles statement missing"
  }
}

run "example_manifests_render" {
  command = plan

  variables {
    nodepool = {
      name           = "spot-heavy"
      capacity_types = ["spot"]
      cpu_limit      = 64
    }
  }

  assert {
    condition     = strcontains(local.nodepool_manifest, "name: spot-heavy") && strcontains(local.nodepool_manifest, "cpu: 64")
    error_message = "NodePool did not pick up the variables"
  }

  assert {
    condition     = strcontains(local.nodepool_manifest, "values: [\"spot\"]") && !strcontains(local.nodepool_manifest, "on-demand")
    error_message = "capacity types not rendered"
  }

  assert {
    condition     = strcontains(local.nodepool_manifest, "values: [\"4\"]")
    error_message = "generation Gt 4 expected for min gen 5"
  }

  assert {
    condition     = strcontains(local.ec2nodeclass_manifest, "role: demo-eks-karpenter-node") && strcontains(local.ec2nodeclass_manifest, "karpenter.sh/discovery: demo-eks") && strcontains(local.ec2nodeclass_manifest, "httpTokens: required")
    error_message = "EC2NodeClass missing role, discovery tag or IMDSv2"
  }
}

run "rejects_bad_auth_mode" {
  command = plan

  variables {
    auth_mode = "keys"
  }

  expect_failures = [var.auth_mode]
}

run "rejects_bad_capacity_type" {
  command = plan

  variables {
    nodepool = { capacity_types = ["reserved"] }
  }

  expect_failures = [var.nodepool]
}

run "rejects_bad_ami_alias" {
  command = plan

  variables {
    ami_alias = "ubuntu"
  }

  expect_failures = [var.ami_alias]
}
