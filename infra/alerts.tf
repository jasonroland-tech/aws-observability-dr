resource "aws_sns_topic" "alerts" {
  name = "lakeview-alerts"
}

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email # confirm the subscription email AWS sends
}

locals {
  alarm_actions = [aws_sns_topic.alerts.arn]
  lb_dims       = { LoadBalancer = data.aws_lb.app.arn_suffix }
  tg_dims       = { LoadBalancer = data.aws_lb.app.arn_suffix, TargetGroup = data.aws_lb_target_group.app.arn_suffix }
  ecs_dims      = { ClusterName = local.cluster, ServiceName = local.service }
  db_dims       = { DBInstanceIdentifier = data.aws_db_instance.portal.db_instance_identifier }
}

# ---------- User facing: is the site up and fast? ----------
resource "aws_cloudwatch_metric_alarm" "no_healthy_targets" {
  alarm_name          = "portal-DOWN-no-healthy-targets"
  alarm_description   = "SEV1: no healthy containers behind the load balancer. Runbook: docs/runbook.md#site-down"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HealthyHostCount"
  dimensions          = local.tg_dims
  statistic           = "Minimum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "LessThanThreshold"
  treat_missing_data  = "breaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "target_5xx" {
  alarm_name          = "portal-5xx-errors"
  alarm_description   = "SEV2: the app is returning server errors. Runbook: docs/runbook.md#errors"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  dimensions          = local.lb_dims
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 5
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "slow" {
  alarm_name          = "portal-slow-p95"
  alarm_description   = "SEV3: 95th percentile response time over 1 second for 10 minutes."
  namespace           = "AWS/ApplicationELB"
  metric_name         = "TargetResponseTime"
  dimensions          = local.lb_dims
  extended_statistic  = "p95"
  period              = 300
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
}

# ---------- Capacity ----------
resource "aws_cloudwatch_metric_alarm" "ecs_cpu" {
  alarm_name          = "portal-ecs-cpu-high"
  alarm_description   = "Containers above 80% CPU for 10 minutes. Consider scaling out."
  namespace           = "AWS/ECS"
  metric_name         = "CPUUtilization"
  dimensions          = local.ecs_dims
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "db_cpu" {
  alarm_name          = "portal-db-cpu-high"
  namespace           = "AWS/RDS"
  metric_name         = "CPUUtilization"
  dimensions          = local.db_dims
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanThreshold"
  alarm_actions       = local.alarm_actions
}

resource "aws_cloudwatch_metric_alarm" "db_storage" {
  alarm_name          = "portal-db-storage-low"
  alarm_description   = "Under 2 GB free. A full disk takes the database down."
  namespace           = "AWS/RDS"
  metric_name         = "FreeStorageSpace"
  dimensions          = local.db_dims
  statistic           = "Minimum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 2147483648
  comparison_operator = "LessThanThreshold"
  alarm_actions       = local.alarm_actions
}

# ---------- Application logs: turn a log line into a metric and an alarm ----------
resource "aws_cloudwatch_log_metric_filter" "db_failures" {
  name           = "portal-db-connection-failures"
  log_group_name = "/lakeview/patient-portal"
  pattern        = "\"database check failed\""

  metric_transformation {
    name          = "DatabaseConnectionFailures"
    namespace     = "Lakeview/PatientPortal"
    value         = "1"
    default_value = "0"
  }
}

resource "aws_cloudwatch_metric_alarm" "db_failures" {
  alarm_name          = "portal-cannot-reach-database"
  alarm_description   = "SEV2: the app logged database connection failures. Runbook: docs/runbook.md#database"
  namespace           = "Lakeview/PatientPortal"
  metric_name         = aws_cloudwatch_log_metric_filter.db_failures.metric_transformation[0].name
  statistic           = "Sum"
  period              = 60
  evaluation_periods  = 1
  threshold           = 3
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = local.alarm_actions
  ok_actions          = local.alarm_actions
}
