# eks-blueprint

Terraform modules for a production-shaped AWS EKS cluster: a three-AZ VPC, the EKS control plane with a small managed node group for system pods, Karpenter for everything else, and a reusable IRSA role module. `examples/complete` wires all four together.

**Status, stated plainly:** this repo has been formatted, validated, linted and plan-tested with `mock_provider "aws"`. It has **not** been applied to a live AWS account. No AWS credentials were used to build it. Mock tests prove that the configuration evaluates and that the planned attributes (CIDRs, tags, trust policies, validation rules) are what the code says. They do not prove that AWS accepts every request. Expect to fix small things on a first real `apply`, and read the plan before running it.

## Architecture

```mermaid
flowchart TB
  subgraph VPC["VPC /16, 3 AZs"]
    direction TB
    PUB["public /20 x3<br/>NAT gateways, internet LBs"]
    PRIV["private /20 x3<br/>nodes and pods<br/>karpenter.sh/discovery tag"]
    INTRA["intra /24 x3<br/>control plane ENIs, no internet route"]
    EP["S3 gateway endpoint<br/>interface endpoints: ecr, sts, ec2, logs"]
  end
  PUB -- "NAT egress" --> PRIV
  PRIV --> EP
  subgraph EKS["EKS module"]
    CP["control plane<br/>private endpoint, KMS secrets,<br/>5 log types, access entries"]
    NG["managed node group<br/>system pods, tainted"]
    OIDC["IAM OIDC provider"]
  end
  INTRA --> CP
  PRIV --> NG
  CP --> OIDC
  subgraph KARP["Karpenter module"]
    CTRL["controller role<br/>Pod Identity or IRSA"]
    NODE["node role + EC2_LINUX access entry"]
    Q["SQS queue + 4 EventBridge rules<br/>spot, rebalance, state change, health"]
  end
  OIDC --> CTRL
  Q --> CTRL
  CTRL -- "launches" --> NODE
  OIDC --> IRSA["irsa module<br/>one role per service account"]
```

## Modules

| Module | What it creates |
|---|---|
| `modules/vpc` | VPC, public/private/intra subnets over exactly 3 AZs, one private route table per AZ, NAT (`single`, `per_az` or `none`), S3 gateway endpoint and interface endpoints, EKS and Karpenter discovery tags |
| `modules/eks` | Cluster, KMS key (rotation on) for secrets, CloudWatch log group, managed node group with a `CriticalAddonsOnly` taint, managed add-ons, IAM OIDC provider, access entries (API authentication mode, no `aws-auth` ConfigMap) |
| `modules/karpenter` | Controller policy and role (Pod Identity or IRSA), node role with EC2_LINUX access entry, SQS interruption queue, four EventBridge rules, example `NodePool` and `EC2NodeClass` rendered as outputs |
| `modules/irsa` | IAM role whose trust policy pins `aud` and one or more exact `namespace:serviceaccount` subjects. Wildcards are rejected by validation |

Subnet layout inside the VPC `/16` is fixed so it can be tested: public `/20` indexes 0 to 2, private `/20` indexes 4 to 6, intra `/24` indexes 240 to 242.

## Usage

```hcl
module "vpc" {
  source       = "github.com/VirkUsman/eks-blueprint//modules/vpc"
  name         = "prod"
  cluster_name = "prod"
  azs          = ["us-east-1a", "us-east-1b", "us-east-1c"]
  nat_strategy = "per_az"
}

module "eks" {
  source                   = "github.com/VirkUsman/eks-blueprint//modules/eks"
  cluster_name             = "prod"
  subnet_ids               = module.vpc.private_subnet_ids
  control_plane_subnet_ids = module.vpc.intra_subnet_ids
}

module "karpenter" {
  source                    = "github.com/VirkUsman/eks-blueprint//modules/karpenter"
  cluster_name              = module.eks.cluster_name
  cluster_security_group_id = module.eks.cluster_primary_security_group_id
  auth_mode                 = "pod_identity"
}
```

The full wiring, including an external-dns IRSA role, is in [`examples/complete`](examples/complete/main.tf). After `apply` you still install the Karpenter Helm chart yourself, set `settings.interruptionQueue` to the `karpenter_interruption_queue` output, and apply the rendered `nodepool_manifest` and `ec2nodeclass_manifest` outputs. This repo does not manage in-cluster resources.

## Trade-offs

- **Private API endpoint by default.** Safer, but `terraform apply` and `kubectl` must run from inside the VPC or over VPN. Set `endpoint_public_access = true` with `public_access_cidrs` if you cannot.
- **NAT strategy.** `per_az` avoids cross-AZ egress and a single-zone failure taking out egress, at the price of three NAT gateways. `single` is cheaper and fine for dev. `none` relies on the VPC endpoints only, so nodes cannot reach anything outside AWS.
- **Intra subnets for control plane ENIs** keep them off the pod subnets. The cost is three more subnets to size.
- **Private `/20` subnets** give about 4,000 addresses each. With the default VPC CNI every pod takes a VPC IP, so large clusters will need bigger subnets or secondary CIDRs. The layout is deliberately not configurable.
- **Pod Identity is the default for Karpenter,** IRSA stays available. Pod Identity needs the `eks-pod-identity-agent` add-on, which the EKS module installs by default.
- **System node group is tainted** (`CriticalAddonsOnly`), so the Karpenter chart and CoreDNS need the matching toleration. The nodes use a fixed instance type list, not Karpenter.
- **The Karpenter controller policy follows the upstream v1 policy** as written from the published template. Diff it against the policy of the Karpenter version you deploy.
- **OIDC thumbprint is not fetched.** The provider needs `hashicorp/aws >= 6.0`, where the thumbprint is optional. The AWS provider is pinned to `>= 6.0.0, < 7.0.0` and the plan tests ran against v6.74.0.
- **`ami_alias` defaults to `al2023@latest`,** which moves nodes on every AMI release. Pin a version for production.

## Tests

Every module has a `tests/*.tftest.hcl` suite using `command = plan` and `mock_provider "aws"`. They assert, among other things:

- vpc: 3 subnets per tier, exact CIDRs, no overlap, discovery and ELB tags, NAT count per strategy, endpoint toggles
- eks: private-only endpoint by default, KMS and key rotation, five log types, taint on system nodes, access entry plus policy association per principal
- irsa: trust policy `Federated` principal, `aud` and `sub` conditions for the exact subject
- karpenter: Pod Identity versus IRSA, node role and EC2_LINUX access entry, four EventBridge rules with the right patterns, controller policy scoping, rendered manifests
- every `validation` block via `expect_failures`

Results from the last run, on an Apple Silicon Mac with Terraform 1.16.4, TFLint 0.64.0 and AWS ruleset 0.38.0:

| Directory | `terraform validate` | `terraform test` |
|---|---|---|
| modules/irsa | pass | 6 passed, 0 failed |
| modules/vpc | pass | 13 passed, 0 failed |
| modules/eks | pass | 13 passed, 0 failed |
| modules/karpenter | pass | 10 passed, 0 failed |
| examples/complete | pass | 4 passed, 0 failed |

`terraform fmt -check -recursive` and `tflint --recursive` both report nothing.

Run it yourself:

```sh
terraform fmt -check -recursive
tflint --init && tflint --recursive
for d in modules/irsa modules/vpc modules/eks modules/karpenter examples/complete; do
  terraform -chdir=$d init -backend=false
  terraform -chdir=$d validate
  terraform -chdir=$d test
done
```

CI (`.github/workflows/ci.yml`) runs the same steps. It uses the latest Terraform and TFLint, so a new release can break it before it breaks the code.

## What is not covered

No `apply`, so no check of IAM propagation, AWS API errors, quota limits or real EKS add-on version compatibility. No cost or latency figures are given because none were measured. No in-cluster resources and no Helm releases are managed here.

## Review findings

Reviewed on 2026-11-29 against the upstream Karpenter v1 reference template and the current AWS provider release. Sources:

- https://github.com/aws/karpenter-provider-aws/blob/main/website/content/en/docs/getting-started/getting-started-with-karpenter/cloudformation.yaml
- https://karpenter.sh/docs/concepts/nodepools/ and https://karpenter.sh/docs/concepts/nodeclasses/
- https://github.com/terraform-aws-modules/terraform-aws-eks/tree/master/modules/karpenter
- https://registry.terraform.io/providers/hashicorp/aws/latest (6.74.0 at review time)

The reference template is the `main` branch, so some items may need a Karpenter release newer than the one you deploy. Each fix has a plan test in `modules/karpenter/tests/karpenter.tftest.hcl` or the module's own tests.

1. **Missing `ec2:RebootInstances` in scoped deletion.** Why it mattered: upstream grants it next to Terminate and DeleteLaunchTemplate, with the same cluster-owned and nodepool tag conditions. Fix: added to `AllowScopedDeletion`.
2. **Capacity reservations and placement groups not launchable.** Why: upstream lists `capacity-reservation/*` and `placement-group/*` as RunInstances and CreateFleet resources, and the matching Describe actions (`DescribeCapacityReservations`, `DescribePlacementGroups`, `DescribeInstanceStatus`). Fix: added both resources and the three read actions.
3. **`ec2:CreateTags` on existing instances had no tag-key limit.** Why: upstream restricts it to `eks:eks-cluster-name`, `karpenter.sh/nodeclaim` and `Name`, so the controller cannot rewrite other tags. Fix: added the `ForAllValues:StringEquals` on `aws:TagKeys` and the `StringEqualsIfExists` cluster-name condition.
4. **No `iam:ListInstanceProfiles` and no zonal shift read.** Why: upstream grants both, the first for instance profile discovery and the second as `arc-zonal-shift:GetManagedResource` scoped to this cluster. Fix: added `AllowUnscopedInstanceProfileListAction` and `AllowZonalShiftStatusReadOnly`.
5. **Provider pinned below v6.** Why: the pin `< 6.0.0` kept the modules off the current major, which was 6.74.0 at review time. Fix: pin is now `>= 6.0.0, < 7.0.0`, `data.aws_region` uses `.region` instead of the deprecated `.name`, lock files were regenerated, and all plan tests pass on v6.74.0.

Checked and already matching upstream: the SQS queue (300 second retention, SQS managed SSE), the queue policy (`events.amazonaws.com` and `sqs.amazonaws.com` send, TLS-only deny), the four EventBridge rules (spot interruption, rebalance, instance state change, AWS Health event), the PassRole, instance profile, `eks:DescribeCluster`, SSM, pricing and SQS statements, the NodePool v1 fields (`nodeClassRef` group, kind and name, `expireAfter` under `spec.template.spec`, `consolidationPolicy: WhenEmptyOrUnderutilized`, `consolidateAfter`) and the EC2NodeClass v1 fields (`amiSelectorTerms` alias, `role`, subnet and security group selectors, `metadataOptions`).

Not done: upstream main also defines a fifth rule for `EC2 Capacity Reservation Instance Interruption Warning`. It is not added here because it needs a Karpenter release that consumes that message. NodePool `disruption.budgets` is not set, so Karpenter's default applies.

## License

MIT
