# Lab guide: monitoring, alerting and disaster recovery

**Scenario:** The patient portal is live, and nobody knows it's broken until a nurse calls the help desk. You give the platform eyes and a safety net: a dashboard, alarms that email a person with a runbook link, daily database backups copied to a second region, a timed restore, and a game day where you break it on purpose and write the incident report. Then the business asks what it all costs, and you answer in dollars.

**Four parts, 40 to 45 minutes each. Cost:** the platform (about $0.30 an hour with production settings, less after Part 4) plus pennies for alarms and backups. A test restore in us-west-2 runs about 30 minutes of a micro database. Destroy everything at the end of each session.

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

## Part 4: The bill: find it, cut it, prove it (40 min)

Managers think in dollars, not diagrams. This part answers "what does this cost, and can it cost less?" with numbers.

**15. See the bill by service.** Cost Explorer shows what's already been charged (it lags about a day):
```bash
aws ce get-cost-and-usage --time-period Start=$(date -v-14d +%Y-%m-%d),End=$(date +%Y-%m-%d) \
  --granularity DAILY --metrics UnblendedCost --group-by Type=DIMENSION,Key=SERVICE \
  --query "ResultsByTime[-1].Groups[?Metrics.UnblendedCost.Amount>'0.01'].[Keys[0],Metrics.UnblendedCost.Amount]" --output table
```
In the console: Billing and Cost Management > **Cost Explorer** > Group by **Service**, last 14 days, daily. 📸 the chart.
*If the dev account can't open Cost Explorer,* the management account controls that: sign in there and filter **Linked account = lakeview-dev**. The first time Cost Explorer is turned on, data can take up to a day to appear.

**16. Price what's running right now.** Cost Explorer shows the past; this shows what the next month will cost if nothing changes:
```bash
python3 scripts/cost-review.py
```
[`cost-review.py`](scripts/cost-review.py) lists every always on resource with an estimated monthly cost, totals it by service, names the biggest line, and lists **waste**: unattached disks, unused Elastic IPs, stopped instances still paying for disks, old snapshots and logs kept forever. It's read only. 📸 the output.
With the platform at its defaults, expect **VPC** (two NAT gateways and public IPs) and **RDS** (Multi AZ) near the top. Every public IPv4 address bills hourly, which surprises people.

**17. Cut it through code.** Dev runs production settings (`production_like = true` in aws-app-platform): a NAT gateway in **each** AZ and a database copy in a **second** AZ. That's right for production and expensive for dev. In `aws-app-platform/envs/dev`, set `production_like = false` in `terraform.tfvars`, then:
```bash
terraform plan    # read it: one NAT gateway and its Elastic IP destroyed, the database changed to single AZ in place
terraform apply
```
If the platform runs from the pipeline (AWS Lab 3, Part 4), make the same change the team way instead: set the repo variable `PRODUCTION_LIKE` to `false` in aws-app-platform and run **terraform-pipeline**, so the next pipeline run doesn't put it back.
Run `python3 scripts/cost-review.py` again. 📸 the new total.
*The trade off, said out loud:* dev can now lose a zone and go down for a while. Nobody is harmed, so the saving is worth it. Production keeps `production_like = true`.

**18. Write it up and guard it.**
- Fill in [`docs/cost-review.md`](docs/cost-review.md): before, findings, changes, after, savings per month and percent, and two sentences for a manager. Like the incident report, this document shows judgment, not just clicking.
- `terraform apply` here adds the dev account's own budget ([`cost.tf`](infra/cost.tf)): an email at 80% of $30 and when the month is forecast to go over. Confirm the email AWS sends.
- Billing and Cost Management > **Cost Anomaly Detection**: if a services monitor exists (AWS creates one by default), add an **alert subscription**: daily summary, your email, alert when the impact is above **$5**. 📸

**19. Clean up.** `terraform destroy` here **first**, then the platform. Backup vaults with recovery points must be emptied before they delete: AWS Backup > each vault > delete recovery points (both regions). The budget is deleted with this stack.

## Interview talking points

- **"How do you know it's down before users do?"** Alarms on the user experience (healthy targets, 5xx, p95), not just CPU, each with a runbook.
- **"What's your RTO and RPO?"** Measured, not guessed: you restored cross region and timed it.
- **"Tell me about an incident."** Walk through the game day RCA: alarm, flow logs, CloudTrail, fix through code, prevention.
- **"How would you cut our AWS bill?"** See it by service, price what's running, find waste, then change the biggest line through code with the trade off stated. Measure before and after, and add a budget and anomaly alerts so it stays fixed.
