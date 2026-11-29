mock_provider "aws" {}

variables {
  name         = "demo"
  cluster_name = "demo-eks"
  azs          = ["us-east-1a", "us-east-1b", "us-east-1c"]
}

run "subnet_counts_and_cidrs" {
  command = plan

  assert {
    condition     = length(aws_subnet.public) == 3 && length(aws_subnet.private) == 3 && length(aws_subnet.intra) == 3
    error_message = "expected three subnets in each tier"
  }

  assert {
    condition     = [for s in aws_subnet.public : s.cidr_block] == ["10.0.0.0/20", "10.0.16.0/20", "10.0.32.0/20"]
    error_message = "public CIDRs differ from the documented layout"
  }

  assert {
    condition     = [for s in aws_subnet.private : s.cidr_block] == ["10.0.64.0/20", "10.0.80.0/20", "10.0.96.0/20"]
    error_message = "private CIDRs differ from the documented layout"
  }

  assert {
    condition     = [for s in aws_subnet.intra : s.cidr_block] == ["10.0.240.0/24", "10.0.241.0/24", "10.0.242.0/24"]
    error_message = "intra CIDRs differ from the documented layout"
  }

  assert {
    condition     = join(",", [for s in aws_subnet.private : s.availability_zone]) == join(",", var.azs)
    error_message = "private subnets are not spread over the given AZs"
  }
}

run "subnet_ranges_do_not_overlap" {
  command = plan

  assert {
    condition = length(distinct(concat(
      [for s in aws_subnet.public : s.cidr_block],
      [for s in aws_subnet.private : s.cidr_block],
      [for s in aws_subnet.intra : s.cidr_block],
    ))) == 9
    error_message = "subnet CIDRs collide"
  }
}

run "eks_discovery_tags" {
  command = plan

  assert {
    condition     = alltrue([for s in aws_subnet.public : s.tags["kubernetes.io/role/elb"] == "1"])
    error_message = "public subnets need kubernetes.io/role/elb"
  }

  assert {
    condition     = alltrue([for s in aws_subnet.private : s.tags["kubernetes.io/role/internal-elb"] == "1" && s.tags["karpenter.sh/discovery"] == "demo-eks"])
    error_message = "private subnets need internal-elb and karpenter discovery tags"
  }

  assert {
    condition     = alltrue([for s in concat(aws_subnet.public, aws_subnet.private) : s.tags["kubernetes.io/cluster/demo-eks"] == "shared"])
    error_message = "cluster ownership tag missing"
  }

  assert {
    condition     = alltrue([for s in aws_subnet.intra : !contains(keys(s.tags), "kubernetes.io/role/elb")])
    error_message = "intra subnets must not be load balancer targets"
  }
}

run "nat_per_az_is_default" {
  command = plan

  assert {
    condition     = length(aws_nat_gateway.this) == 3 && length(aws_route.private_nat) == 3
    error_message = "per_az should create three NAT gateways and three routes"
  }
}

run "nat_single" {
  command = plan

  variables {
    nat_strategy = "single"
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 1 && length(aws_eip.nat) == 1 && length(aws_route.private_nat) == 3
    error_message = "single should create one NAT gateway shared by three routes"
  }
}

run "nat_none" {
  command = plan

  variables {
    nat_strategy = "none"
  }

  assert {
    condition     = length(aws_nat_gateway.this) == 0 && length(aws_route.private_nat) == 0
    error_message = "none should create no NAT and no default route"
  }
}

run "endpoints_enabled" {
  command = plan

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 5 && length(aws_vpc_endpoint.s3) == 1
    error_message = "expected five interface endpoints and one S3 gateway endpoint"
  }

  assert {
    condition     = aws_vpc_endpoint.interface["ecr.dkr"].private_dns_enabled
    error_message = "interface endpoints need private DNS"
  }
}

run "endpoints_disabled" {
  command = plan

  variables {
    enable_endpoints = false
  }

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 0 && length(aws_vpc_endpoint.s3) == 0 && length(aws_security_group.endpoints) == 0
    error_message = "no endpoint resources expected"
  }
}

run "no_cluster_name_skips_cluster_tag" {
  command = plan

  variables {
    cluster_name = null
  }

  assert {
    condition     = !contains(keys(aws_subnet.public[0].tags), "kubernetes.io/cluster/demo-eks")
    error_message = "cluster tag should be absent"
  }
}

run "rejects_wrong_az_count" {
  command = plan
  variables {
    azs = ["us-east-1a", "us-east-1b"]
  }
  expect_failures = [var.azs]
}

run "rejects_bad_nat_strategy" {
  command = plan
  variables {
    nat_strategy = "many"
  }
  expect_failures = [var.nat_strategy]
}

run "rejects_non_slash16" {
  command = plan
  variables {
    cidr = "10.0.0.0/24"
  }
  expect_failures = [var.cidr]
}

run "rejects_bad_name" {
  command = plan
  variables {
    name = "Bad_Name"
  }
  expect_failures = [var.name]
}
