#!/usr/bin/env python3
"""Cost review for the Lakeview dev account: what's running, what it costs a month, and what's waste.

Read only. Uses the AWS CLI you're already signed in with (no extra packages).
Prices are approximate us-east-2 on demand list prices, good enough to rank what matters.
Confirm anything you act on with the AWS Pricing Calculator.

    python3 scripts/cost-review.py            # region from AWS_REGION, default us-east-2
"""
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta, timezone

HOURS = 730  # hours in an average month
REGION = os.environ.get("AWS_REGION", "us-east-2")

# Approximate hourly prices, us-east-2, on demand.
PRICE = {
    "nat_gateway": 0.045,
    "alb": 0.0225,
    "public_ipv4": 0.005,
    "eks_cluster": 0.10,
    "interface_endpoint_per_az": 0.01,
    "fargate_vcpu": 0.04048,
    "fargate_gb": 0.004445,
    "fargate_arm_vcpu": 0.03238,
    "fargate_arm_gb": 0.00356,
}
EC2 = {"t3.micro": 0.0104, "t3.small": 0.0208, "t3.medium": 0.0416,
       "t4g.micro": 0.0084, "t4g.small": 0.0168, "t4g.medium": 0.0336}
RDS = {"db.t4g.micro": 0.016, "db.t4g.small": 0.032, "db.t3.micro": 0.018, "db.t3.small": 0.036}
GP3_GB_MONTH = 0.08
RDS_GP3_GB_MONTH = 0.115
SNAPSHOT_GB_MONTH = 0.05
WAF_ACL_MONTH = 5.0
WAF_RULE_MONTH = 1.0


def aws(*args):
    cmd = ["aws", *args, "--region", REGION, "--output", "json"]
    out = subprocess.run(cmd, capture_output=True, text=True)
    if out.returncode != 0:
        return None
    return json.loads(out.stdout or "null")


rows = []   # (monthly $, service, item, note)
waste = []  # (monthly $, item, why, fix)


def add(monthly, service, item, note=""):
    rows.append((monthly, service, item, note))


# ---------- What's running ----------
for nat in (aws("ec2", "describe-nat-gateways", "--filter", "Name=state,Values=available") or {}).get("NatGateways", []):
    add(PRICE["nat_gateway"] * HOURS, "VPC", f"NAT gateway {nat['NatGatewayId']}", "plus $0.045 per GB processed")

for lb in (aws("elbv2", "describe-load-balancers") or {}).get("LoadBalancers", []):
    add(PRICE["alb"] * HOURS, "Load balancing", f"{lb['Type']} load balancer {lb['LoadBalancerName']}", "plus usage (LCUs)")

addresses = (aws("ec2", "describe-addresses") or {}).get("Addresses", [])
public_ips = len(addresses)
for eni in (aws("ec2", "describe-network-interfaces") or {}).get("NetworkInterfaces", []):
    assoc = eni.get("Association") or {}
    if assoc.get("PublicIp") and not assoc.get("AllocationId"):
        public_ips += 1
if public_ips:
    add(PRICE["public_ipv4"] * HOURS * public_ips, "VPC", f"{public_ips} public IPv4 addresses", "every public IP is billed, attached or not")

for page in (aws("ec2", "describe-instances", "--filters", "Name=instance-state-name,Values=running") or {}).get("Reservations", []):
    for inst in page["Instances"]:
        itype = inst["InstanceType"]
        price = EC2.get(itype)
        add(price * HOURS if price else 0, "EC2", f"instance {inst['InstanceId']} ({itype})", "" if price else "price not in table: check the calculator")

for db in (aws("rds", "describe-db-instances") or {}).get("DBInstances", []):
    cls, multi = db["DBInstanceClass"], db.get("MultiAZ", False)
    copies = 2 if multi else 1
    hourly = RDS.get(cls)
    storage = db.get("AllocatedStorage", 0) * RDS_GP3_GB_MONTH * copies
    monthly = (hourly * HOURS * copies if hourly else 0) + storage
    add(monthly, "RDS", f"{db['DBInstanceIdentifier']} ({cls}, {'Multi AZ' if multi else 'single AZ'})",
        "Multi AZ doubles the price" if multi else "")

for cluster_arn in (aws("ecs", "list-clusters") or {}).get("clusterArns", []):
    tasks = (aws("ecs", "list-tasks", "--cluster", cluster_arn, "--desired-status", "RUNNING") or {}).get("taskArns", [])
    if not tasks:
        continue
    described = (aws("ecs", "describe-tasks", "--cluster", cluster_arn, "--tasks", *tasks[:100]) or {}).get("tasks", [])
    for t in described:
        vcpu, gb = int(t["cpu"]) / 1024, int(t["memory"]) / 1024
        arm = (t.get("attributes") and any(a.get("value") == "arm64" for a in t["attributes"]))
        v = PRICE["fargate_arm_vcpu"] if arm else PRICE["fargate_vcpu"]
        g = PRICE["fargate_arm_gb"] if arm else PRICE["fargate_gb"]
        add((vcpu * v + gb * g) * HOURS, "ECS Fargate", f"task {t['taskArn'].split('/')[-1][:12]} ({vcpu:g} vCPU, {gb:g} GB)")

for name in (aws("eks", "list-clusters") or {}).get("clusters", []):
    add(PRICE["eks_cluster"] * HOURS, "EKS", f"cluster {name}", "control plane only; nodes are listed as EC2")

for ep in (aws("ec2", "describe-vpc-endpoints") or {}).get("VpcEndpoints", []):
    if ep.get("VpcEndpointType") == "Interface":
        azs = max(1, len(ep.get("SubnetIds", [])))
        add(PRICE["interface_endpoint_per_az"] * HOURS * azs, "VPC", f"interface endpoint {ep['ServiceName'].split('.')[-1]}")

for acl in (aws("wafv2", "list-web-acls", "--scope", "REGIONAL") or {}).get("WebACLs", []):
    detail = aws("wafv2", "get-web-acl", "--scope", "REGIONAL", "--name", acl["Name"], "--id", acl["Id"]) or {}
    rules = len(detail.get("WebACL", {}).get("Rules", []))
    add(WAF_ACL_MONTH + WAF_RULE_MONTH * rules, "WAF", f"web ACL {acl['Name']} ({rules} rules)", "plus $0.60 per million requests")

# ---------- Waste: paying for things nobody uses ----------
for vol in (aws("ec2", "describe-volumes", "--filters", "Name=status,Values=available") or {}).get("Volumes", []):
    waste.append((vol["Size"] * GP3_GB_MONTH, f"EBS volume {vol['VolumeId']} ({vol['Size']} GB)",
                  "not attached to anything", "snapshot it if needed, then delete"))

for addr in addresses:
    if not addr.get("AssociationId"):
        waste.append((PRICE["public_ipv4"] * HOURS, f"Elastic IP {addr.get('PublicIp')}", "allocated but not attached", "release it"))

for page in (aws("ec2", "describe-instances", "--filters", "Name=instance-state-name,Values=stopped") or {}).get("Reservations", []):
    for inst in page["Instances"]:
        gb = 0
        for bdm in inst.get("BlockDeviceMappings", []):
            vid = bdm.get("Ebs", {}).get("VolumeId")
            if vid:
                vols = (aws("ec2", "describe-volumes", "--volume-ids", vid) or {}).get("Volumes", [])
                gb += sum(v["Size"] for v in vols)
        waste.append((gb * GP3_GB_MONTH, f"stopped instance {inst['InstanceId']}", "stopped, but its disks still bill",
                      "terminate it if it isn't coming back"))

cutoff = datetime.now(timezone.utc) - timedelta(days=30)
for snap in (aws("ec2", "describe-snapshots", "--owner-ids", "self") or {}).get("Snapshots", []):
    started = datetime.fromisoformat(snap["StartTime"].replace("Z", "+00:00"))
    if started < cutoff:
        waste.append((snap["VolumeSize"] * SNAPSHOT_GB_MONTH, f"snapshot {snap['SnapshotId']} ({snap['VolumeSize']} GB)",
                      f"older than 30 days ({started:%Y-%m-%d})", "delete, or let AWS Backup manage retention"))

for group in (aws("logs", "describe-log-groups") or {}).get("logGroups", []):
    if "retentionInDays" not in group:
        mb = group.get("storedBytes", 0) / 1_000_000
        waste.append((mb / 1000 * 0.03, f"log group {group['logGroupName']} ({mb:.1f} MB)",
                      "logs kept forever", "set a retention period (14 or 30 days)"))

# ---------- Report ----------
if not rows and not waste:
    print(f"Nothing billable found in {REGION}, or the CLI isn't signed in (try: aws sso login).")
    sys.exit(0)

rows.sort(reverse=True)
total = sum(r[0] for r in rows)
print(f"\nLakeview dev account, {REGION}, {datetime.now():%Y-%m-%d %H:%M}")
print(f"\n{'Monthly':>9}  {'Service':<15} Item")
print(f"{'-'*9}  {'-'*15} {'-'*50}")
for monthly, service, item, note in rows:
    print(f"${monthly:8.2f}  {service:<15} {item}" + (f"   ({note})" if note else ""))
print(f"{'-'*9}")
print(f"${total:8.2f}  estimated per month if left running ({total / HOURS:.3f} per hour)")
by_service = {}
for monthly, service, _, _ in rows:
    by_service[service] = by_service.get(service, 0) + monthly
print("\nBy service:")
for service, monthly in sorted(by_service.items(), key=lambda kv: -kv[1]):
    print(f"  ${monthly:8.2f}  {service:<15} {monthly / total:5.0%}" if total else f"  ${monthly:8.2f}  {service}")
top = max(by_service.items(), key=lambda kv: kv[1])
print(f"\nBiggest line: {top[0]} at about ${top[1]:.2f} a month. Start there.")

print("\nWaste (paying for things nobody uses):")
if waste:
    waste.sort(reverse=True)
    for monthly, item, why, fix in waste:
        print(f"  ${monthly:7.2f}/mo  {item}: {why}. Fix: {fix}.")
    print(f"  ${sum(w[0] for w in waste):7.2f}/mo  total waste")
else:
    print("  none found")
print("\nPrices are approximate list prices. Data transfer and request charges are extra.")
