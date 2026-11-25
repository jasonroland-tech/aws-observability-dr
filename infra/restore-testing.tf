# Capstone: prove the backups work without anyone doing it by hand.
# Every week AWS Backup restores the latest database backup, keeps it for 1 hour so it can be checked,
# then deletes it. The result (and how long the restore took) is recorded in AWS Backup.
resource "aws_backup_restore_testing_plan" "weekly" {
  name                = "lakeview_weekly_restore_test" # underscores only: AWS doesn't allow hyphens here
  schedule_expression = "cron(0 10 ? * MON *)"         # Mondays 4 AM Central

  recovery_point_selection {
    algorithm             = "LATEST_WITHIN_WINDOW"
    include_vaults        = [aws_backup_vault.primary.arn]
    recovery_point_types  = ["SNAPSHOT"]
    selection_window_days = 7
  }
}

resource "aws_backup_restore_testing_selection" "portal_db" {
  name                      = "portal_database"
  restore_testing_plan_name = aws_backup_restore_testing_plan.weekly.name
  protected_resource_type   = "RDS"
  iam_role_arn              = aws_iam_role.backup.arn
  protected_resource_arns   = [data.aws_db_instance.portal.db_instance_arn]
  validation_window_hours   = 1

  # Restore into the app's private database subnets, on the smallest instance.
  restore_metadata_overrides = {
    dbsubnetgroupname = data.aws_db_instance.portal.db_subnet_group
    dbinstanceclass   = "db.t4g.micro"
  }
}

# A restore test that FAILS is the one that matters. Email it.
resource "aws_cloudwatch_event_rule" "restore_failed" {
  name        = "lakeview-restore-test-failed"
  description = "AWS Backup restore job failed"
  event_pattern = jsonencode({
    source        = ["aws.backup"]
    "detail-type" = ["Restore Job State Change"]
    detail        = { status = ["FAILED", "ABORTED"] }
  })
}

resource "aws_cloudwatch_event_target" "restore_failed" {
  rule = aws_cloudwatch_event_rule.restore_failed.name
  arn  = aws_sns_topic.alerts.arn
}

resource "aws_sns_topic_policy" "alerts" {
  arn = aws_sns_topic.alerts.arn
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "CloudWatchAlarms"
        Effect    = "Allow"
        Principal = { Service = "cloudwatch.amazonaws.com" }
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.alerts.arn
      },
      {
        Sid       = "EventBridge"
        Effect    = "Allow"
        Principal = { Service = "events.amazonaws.com" }
        Action    = "sns:Publish"
        Resource  = aws_sns_topic.alerts.arn
      },
    ]
  })
}
