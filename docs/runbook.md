# On call runbook: Lakeview patient portal

Every alarm description links here. Start with the dashboard: CloudWatch > Dashboards > `lakeview-patient-portal`.

## Site down
Alarm: `portal-DOWN-no-healthy-targets` (SEV1)
1. ECS > cluster `lakeview-dev` > service `patient-portal` > **Events**: are tasks failing health checks, failing to start, or rolling back?
2. Logs: CloudWatch > `/lakeview/patient-portal`, newest streams. Look for crashes at startup.
3. Recent change? GitHub Actions deploy history and CloudTrail (`UpdateService`, `RegisterTaskDefinition`).
4. Mitigate first: redeploy the last good task definition revision, then investigate.

## Errors
Alarm: `portal-5xx-errors` (SEV2)
1. Dashboard: did errors start with a deploy, or with a traffic spike?
2. Logs Insights on `/lakeview/patient-portal`:
   ```
   fields @timestamp, @message | filter @message like / 5\d\d / | sort @timestamp desc | limit 50
   ```
3. If it's one endpoint, check what it depends on (database: see below).

## Database
Alarm: `portal-cannot-reach-database` (SEV2)
1. Is RDS up? RDS > `lakeview-dev-portal` > Status, and the Events tab.
2. Can the app reach it? Security group `lakeview-dev-db` must allow 5432 **from** `lakeview-dev-app`.
3. Rejected traffic: CloudWatch > `/lakeview/vpc-flow-logs/lakeview-dev`, filter for port 5432.
4. Who changed it? CloudTrail > `RevokeSecurityGroupIngress` / `ModifyDBInstance`.
5. Fix through Terraform (`terraform apply` in aws-app-platform), not by hand, so the fix sticks.

## Restore the database (DR)
1. AWS Backup > Vaults > `lakeview-dr` (us-west-2) or `lakeview-primary` > pick the recovery point > **Restore**.
2. Record the start and end time; that's the measured RTO. The backup's timestamp gives the RPO.
