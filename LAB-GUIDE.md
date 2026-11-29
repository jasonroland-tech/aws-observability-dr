# Lab guide: monitoring, alerting and disaster recovery

**Scenario:** The patient portal is live, and nobody knows it's broken until a nurse calls the help desk. You give the platform eyes and a safety net: a dashboard, alarms that email a person with a runbook link, daily database backups copied to a second region, a timed restore, and a game day where you break it on purpose and write the incident report.

**Three labs, 40 to 45 minutes each. Cost:** the platform (about $0.12 an hour) plus pennies for alarms and backups. A test restore in us-west-2 runs about 30 minutes of a micro database. Destroy everything at the end of each session.

📸 = screenshot for the README. Redact account IDs and your email.

## Before you start

- [ ] [aws-app-platform](https://github.com/jasonroland-tech/aws-app-platform) **up with the app and database** (`deploy_app = true`, `deploy_database = true`). Ideally the real app from [aws-cicd-oidc](https://github.com/jasonroland-tech/aws-cicd-oidc) is deployed, so `/db` exists.
- [ ] `aws sso login --profile lakeview-dev && export AWS_PROFILE=lakeview-dev`
- [ ] Order matters: **apply this stack after the platform, destroy it before the platform.**

## Part 1: See it and get paged (40 min)

**1. Apply.**
```bash
cd infra
cp terraform.tfvars.example terraform.tfvars      # your email
terraform init -backend-config="bucket=lakeview-tfstate-$(aws sts get-caller-identity --query Account --output text)"
terraform apply
```
Confirm the SNS subscription email from AWS.

**2. Open the dashboard.** `terraform output dashboard_url`. Generate traffic so it has something to show:
```bash
URL=$(cd ../../aws-app-platform/envs/dev && terraform output -raw app_url)
for i in $(seq 1 300); do curl -s -o /dev/null $URL/; done
```
📸 the dashboard.

**3. Understand the alarms.**
| Alarm | Fires when | Severity |
| --- | --- | --- |
| portal-DOWN-no-healthy-targets | No healthy containers for 2 minutes | SEV1 |
| portal-5xx-errors | More than 5 server errors in 5 minutes | SEV2 |
| portal-cannot-reach-database | App logs 3+ database failures in a minute (from a **log metric filter**) | SEV2 |
| portal-slow-p95 | Slowest 5% of requests over 1 second | SEV3 |
| ECS CPU, DB CPU, DB storage | Capacity limits | Warning |

Every description links to [`docs/runbook.md`](docs/runbook.md). An alert without a next step just wakes someone up.

**4. Fire the SEV1 on purpose.** ECS > service `patient-portal` > Update > desired tasks **0**. Within about 3 minutes: email "ALARM: portal-DOWN-no-healthy-targets". Set desired tasks back to **2**; an "OK" email follows. 📸 both emails.

## Part 2: Backups you've actually restored (45 min)

**5. Read the plan.** AWS Backup > Backup plans > `lakeview-portal-daily`: daily at 3 AM Central, kept 7 days, **copied to `lakeview-dr` in us-west-2**.
*Why a second region:* a regional outage or a mistake in one region doesn't take the backups with it.

**6. Back up now.**
```bash
eval "$(terraform output -raw start_backup_now)"
```
AWS Backup > Jobs: wait for **Completed** (about 10 minutes). Then copy it to the DR region: Vaults > `lakeview-primary` > the recovery point > Actions > **Copy** > destination us-west-2, `lakeview-dr`. 📸 the recovery point in **us-west-2**.

**7. Restore in the DR region and time it.** Switch the console to **us-west-2** > AWS Backup > Vaults > `lakeview-dr` > recovery point > **Restore**: instance `lakeview-dr-restore-test`, class db.t4g.micro, default VPC, not public. Note the clock time.
When RDS shows the instance **Available**, note the time again.
- **RTO** (how long to recover): start to Available, probably 15 to 25 minutes.
- **RPO** (how much data you could lose): time since the backup was taken. With daily backups, up to 24 hours.
📸 the available instance. Write both numbers in the README.
*Interview gold:* most people say "we have backups." You can say "I restored to another region in 18 minutes and know my RPO is 24 hours, and here's how I'd shrink it" (point in time recovery, more frequent backups, a cross region read replica).

**8. Delete the restored instance** (us-west-2, RDS > Delete, no final snapshot). It bills while it exists.

**9. Make restore testing automatic.** What you just did by hand, AWS Backup now does every Monday at 4 AM Central (`restore-testing.tf`): restore the latest backup, keep it 1 hour, delete it, record the result and duration. A failed restore emails you. To see it now: AWS Backup > **Restore testing** > `lakeview_weekly_restore_test` > the selection > run it once on demand if the console offers it, or check back after Monday. 📸 the completed restore test with its duration.
*Interview line:* "Our backups are tested every week automatically, and a failed restore pages us."

## Part 3: Game day and incident report (40 min)

**10. Break it the way it really breaks.** Someone "cleans up" a security group. EC2 > Security groups > `lakeview-dev-db` > Inbound rules > delete the 5432 rule from `lakeview-dev-app`. Note the time.

**11. Hit the app.** `for i in $(seq 1 20); do curl -s $URL/db; echo; sleep 2; done`. You'll see `"database": "unavailable"`.

**12. Respond using only the tools.** When **portal-cannot-reach-database** emails you, follow [`docs/runbook.md#database`](docs/runbook.md):
1. RDS is **Available**, so the database is up.
2. The flow logs (`/lakeview/vpc-flow-logs/lakeview-dev`) show **REJECT** to port 5432, so the network is blocking it.
3. CloudTrail **RevokeSecurityGroupIngress** shows who did it and when. 📸

**13. Fix it through code.** In `aws-app-platform/envs/dev`: `terraform plan` shows the missing rule (drift), and `terraform apply` puts it back. `/db` returns `connected` and the alarm emails OK.

**14. Write the incident report.** Copy [`docs/rca-template.md`](docs/rca-template.md) to `docs/rca-2026-xx-xx-db-security-group.md` and fill it in: timeline, root cause with evidence, how it was detected, and action items (for example, an SCP or IAM condition that blocks security group changes outside Terraform). This file is one of the best things in your portfolio.

**15. Clean up.** `terraform destroy` here **first**, then the platform. Backup vaults with recovery points must be emptied before they delete: AWS Backup > each vault > delete recovery points (both regions).

## Interview talking points

- **"How do you know it's down before users do?"** Alarms on the user experience (healthy targets, 5xx, p95), not just CPU, each with a runbook.
- **"What's your RTO and RPO?"** Measured, not guessed: you restored cross region and timed it.
- **"Tell me about an incident."** Walk through the game day RCA: alarm, flow logs, CloudTrail, fix through code, prevention.
