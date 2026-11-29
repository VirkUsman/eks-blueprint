mock_provider "aws" {}

variables {
  role_name         = "external-dns"
  oidc_provider_arn = "arn:aws:iam::123456789012:oidc-provider/oidc.eks.us-east-1.amazonaws.com/id/ABCDEF"
  oidc_provider_url = "oidc.eks.us-east-1.amazonaws.com/id/ABCDEF"
  service_accounts  = ["kube-system:external-dns"]
}

run "trust_policy_pins_subject_and_audience" {
  command = plan

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/ABCDEF:sub"][0] == "system:serviceaccount:kube-system:external-dns"
    error_message = "trust policy sub condition does not pin the service account"
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Condition.StringEquals["oidc.eks.us-east-1.amazonaws.com/id/ABCDEF:aud"] == "sts.amazonaws.com"
    error_message = "trust policy aud condition missing"
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Principal.Federated == var.oidc_provider_arn
    error_message = "federated principal is not the OIDC provider"
  }

  assert {
    condition     = jsondecode(aws_iam_role.this.assume_role_policy).Statement[0].Action == "sts:AssumeRoleWithWebIdentity"
    error_message = "wrong trust action"
  }
}

run "multiple_service_accounts_and_policies" {
  command = plan

  variables {
    service_accounts   = ["a:one", "b:two"]
    policy_arns        = { ro = "arn:aws:iam::aws:policy/ReadOnlyAccess" }
    inline_policy_json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
  }

  assert {
    condition     = length(output.subjects) == 2
    error_message = "expected two subjects"
  }

  assert {
    condition     = length(aws_iam_role_policy_attachment.managed) == 1
    error_message = "managed attachment missing"
  }

  assert {
    condition     = length(aws_iam_role_policy.inline) == 1
    error_message = "inline policy missing"
  }
}

run "no_inline_policy_by_default" {
  command = plan

  assert {
    condition     = length(aws_iam_role_policy.inline) == 0
    error_message = "inline policy should not exist by default"
  }
}

run "rejects_wildcard_service_account" {
  command = plan

  variables {
    service_accounts = ["kube-system:*"]
  }

  expect_failures = [var.service_accounts]
}

run "rejects_https_prefix_in_issuer" {
  command = plan

  variables {
    oidc_provider_url = "https://oidc.eks.us-east-1.amazonaws.com/id/ABCDEF"
  }

  expect_failures = [var.oidc_provider_url]
}

run "rejects_bad_provider_arn" {
  command = plan

  variables {
    oidc_provider_arn = "not-an-arn"
  }

  expect_failures = [var.oidc_provider_arn]
}
