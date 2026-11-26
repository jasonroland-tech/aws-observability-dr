# Monitoring, Alerting and Disaster Recovery on AWS

> **Loom walkthrough:** _link coming soon_

Observability and a safety net for Lakeview's patient portal: a CloudWatch dashboard, alarms on what users feel (with a runbook link in every alert), a log metric filter that turns app errors into pages, daily database backups copied to a second region, a measured cross region restore, and a game day with a written incident report.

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

## Results

| Test | Expected | Result |
| --- | --- | --- |
| SEV1 alarm | Desired tasks 0 → ALARM email, back to 2 → OK email | _pending_ |
| Cross region copy | Recovery point in `lakeview-dr` (us-west-2) | _pending_ |
| Restore | Database restored in us-west-2. **RTO:** __ min. **RPO:** up to 24 h | _pending_ |
| Weekly restore test | Completed with duration recorded | _pending_ |
| Game day | Database alarm fired, root cause found in CloudTrail, fixed by `terraform apply` | _pending_ |
| RCA | [`docs/rca-…md`](docs) | _pending_ |

## Engineering standards

- **Every push:** format and validate checks, tests, and a Trivy scan for misconfigurations and committed secrets, published to the repo's Security tab.
- **Dependabot** opens weekly pull requests to keep GitHub Actions, Terraform providers, packages and base images current.
- **Changes go through pull requests** with a template (what and why, testing, risk and rollback, security impact) and a CODEOWNERS review.

## Run it

See [LAB-GUIDE.md](LAB-GUIDE.md). Watches the stack built by [aws-app-platform](https://github.com/jasonroland-tech/aws-app-platform).
