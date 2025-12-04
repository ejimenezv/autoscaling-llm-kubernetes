# Cleanup Checklist

## Before Cleanup

- [ ] Export any data you want to keep
- [ ] Take screenshots of Grafana dashboards
- [ ] Save load test results
- [ ] Note final costs in deployment log

## Cleanup Steps

Run `./scripts/cleanup.sh` which performs:

- [ ] Delete Helm releases (llm-api, prometheus, gpu-operator)
- [ ] Delete Kubernetes namespaces
- [ ] Wait for ALB deletion
- [ ] Delete cluster components
- [ ] Run terraform destroy

## Verification

Run `./scripts/verify-cleanup.sh` to check:

- [ ] No EKS clusters remaining
- [ ] No VPCs remaining
- [ ] No NAT gateways remaining
- [ ] No load balancers remaining
- [ ] No EC2 instances remaining
- [ ] No ECR repositories remaining

## Manual Checks

- [ ] AWS Console > EKS - No clusters
- [ ] AWS Console > VPC - No project VPCs
- [ ] AWS Console > EC2 - No instances
- [ ] AWS Console > Cost Explorer - No ongoing charges

## Post-Cleanup

- [ ] Update deployment log with final cost
- [ ] Archive project documentation
- [ ] Remove kubectl context: `kubectl config delete-context <context-name>`
