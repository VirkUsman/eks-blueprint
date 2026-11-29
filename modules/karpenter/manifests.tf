locals {
  nodepool_manifest = templatefile("${path.module}/manifests/nodepool.yaml.tpl", {
    name                       = var.nodepool.name
    expire_after               = var.nodepool.expire_after
    architectures              = join(", ", [for v in var.nodepool.architectures : "\"${v}\""])
    capacity_types             = join(", ", [for v in var.nodepool.capacity_types : "\"${v}\""])
    instance_categories        = join(", ", [for v in var.nodepool.instance_categories : "\"${v}\""])
    instance_min_gen_minus_one = var.nodepool.instance_min_gen - 1
    cpu_limit                  = var.nodepool.cpu_limit
    consolidate_after          = var.nodepool.consolidate_after
  })

  ec2nodeclass_manifest = templatefile("${path.module}/manifests/ec2nodeclass.yaml.tpl", {
    name              = var.nodepool.name
    node_role_name    = aws_iam_role.node.name
    ami_alias         = var.ami_alias
    cluster_name      = var.cluster_name
    security_group_id = var.cluster_security_group_id
  })
}
