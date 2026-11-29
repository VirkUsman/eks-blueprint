apiVersion: karpenter.sh/v1
kind: NodePool
metadata:
  name: ${name}
spec:
  template:
    spec:
      nodeClassRef:
        group: karpenter.k8s.aws
        kind: EC2NodeClass
        name: ${name}
      expireAfter: ${expire_after}
      requirements:
        - key: kubernetes.io/arch
          operator: In
          values: [${architectures}]
        - key: kubernetes.io/os
          operator: In
          values: ["linux"]
        - key: karpenter.sh/capacity-type
          operator: In
          values: [${capacity_types}]
        - key: karpenter.k8s.aws/instance-category
          operator: In
          values: [${instance_categories}]
        - key: karpenter.k8s.aws/instance-generation
          operator: Gt
          values: ["${instance_min_gen_minus_one}"]
  limits:
    cpu: ${cpu_limit}
  disruption:
    consolidationPolicy: WhenEmptyOrUnderutilized
    consolidateAfter: ${consolidate_after}
