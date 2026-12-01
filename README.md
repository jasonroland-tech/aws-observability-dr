# Monitoring, Alerting and Disaster Recovery on AWS

> **Loom walkthrough:** _link coming soon_

**AWS Lab 6 of the Lakeview Health cloud engineering series.**

Observability and a safety net for Lakeview's patient portal: a CloudWatch dashboard, alarms on what users feel (with a runbook link in every alert), a log metric filter that turns app errors into pages, daily database backups copied to a second region, a measured cross region restore, a game day with a written incident report, and a cost review that cuts the bill through code and proves the saving.

## What this proves

| Skill | Evidence |
| --- | --- |
| Monitoring | Dashboard for traffic, errors, latency, containers and database ([`dashboard.tf`](infra/dashboard.tf)) |
| Alerting | SEV levels, SNS email, OK notifications, runbook links ([`alerts.tf`](infra/alerts.tf), [`runbook.md`](docs/runbook.md)) |
| Logs to metrics | Log metric filter turns "database check failed" into an alarm |
| Backup and DR | AWS Backup plan with cross region copy ([`backup.tf`](infra/backup.tf)) |
| Measured recovery | Restore into us-west-2 with RTO and RPO recorded |
| Automated restore testing | Weekly AWS Backup restore test, failures emailed ([`restore-testing.tf`](infra/restore-testing.tf)) |
| Incident response | Game day: broken security group found with flow logs and CloudTrail, fixed through Terraform, RCA written |
| Cost management | Cost Explorer by service, a read only cost and waste report ([`cost-review.py`](scripts/cost-review.py)), dev settings cut through code with the trade off stated, dev budget and anomaly alerts ([`cost.tf`](infra/cost.tf), [`cost-review.md`](docs/cost-review.md)) |

## Results

| Test | Expected | Result |
| --- | --- | --- |
| SEV1 alarm | Desired tasks 0 → ALARM email, back to 2 → OK email | _pending_ |
| Cross region copy | Recovery point in `lakeview-dr` (us-west-2) | _pending_ |
| Restore | Database restored in us-west-2. **RTO:** __ min. **RPO:** up to 24 h | _pending_ |
| Weekly restore test | Completed with duration recorded | _pending_ |
| Game day | Database alarm fired, root cause found in CloudTrail, fixed by `terraform apply` | _pending_ |
| RCA | [`docs/rca-…md`](docs) | _pending_ |
| Cost review | Monthly estimate before and after `production_like = false`; saving $__ (__%) | _pending_ |
| Cost guardrails | Dev budget email confirmed; anomaly alert subscription set | _pending_ |

## Engineering standards

- **Every push:** format and validate checks, tests, and a Trivy scan for misconfigurations and committed secrets, published to the repo's Security tab.
- **Dependabot** (paused until this project is built) will open grouped monthly pull requests to keep GitHub Actions, Terraform providers, packages and base images current.
- **Changes go through pull requests** with a template (what and why, testing, risk and rollback, security impact) and a CODEOWNERS review.

## Run it

See [LAB-GUIDE.md](LAB-GUIDE.md). Watches the stack built by [aws-app-platform](https://github.com/jasonroland-tech/aws-app-platform).

---

## Lakeview Health cloud engineering series

| # | Project | Focus |
| --- | --- | --- |
| 1 | [aws-landing-zone](https://github.com/jasonroland-tech/aws-landing-zone) | Organizations, SCPs, org CloudTrail, Okta sign in |
| 2 | [aws-app-platform](https://github.com/jasonroland-tech/aws-app-platform) | VPC, ECS Fargate, ALB with WAF, Multi AZ RDS |
| 3 | [aws-cicd-oidc](https://github.com/jasonroland-tech/aws-cicd-oidc) | GitHub Actions to ECS with OIDC, no stored keys, then Terraform through a PR pipeline |
| 4 | [docker-kubernetes-lab](https://github.com/jasonroland-tech/docker-kubernetes-lab) | Docker, Kubernetes, Helm, then EKS |
| 5 | [aws-ssm-linux-ops](https://github.com/jasonroland-tech/aws-ssm-linux-ops) | Linux and Windows fleet ops with Systems Manager |
| 6 | **aws-observability-dr** (this repo) | Alarms, backups, restore testing and a cost review |
| 7 | [aws-security-automation](https://github.com/jasonroland-tech/aws-security-automation) | GuardDuty, Security Hub, auto remediation, DynamoDB audit log |
| 8 | [aws-cloud-migration](https://github.com/jasonroland-tech/aws-cloud-migration) | Rehost an Azure VM with MGN, then make it highly available |

Identity and access management labs: see the [identity lab series](https://github.com/jasonroland-tech/active-directory-lab#lakeview-health-identity-lab-series).
