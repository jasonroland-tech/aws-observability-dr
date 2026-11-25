resource "aws_cloudwatch_dashboard" "portal" {
  dashboard_name = "lakeview-patient-portal"
  dashboard_body = jsonencode({
    widgets = [
      {
        type = "metric", x = 0, y = 0, width = 12, height = 6
        properties = {
          title  = "Requests and server errors"
          region = var.region
          stat   = "Sum"
          period = 60
          metrics = [
            ["AWS/ApplicationELB", "RequestCount", "LoadBalancer", data.aws_lb.app.arn_suffix],
            [".", "HTTPCode_Target_5XX_Count", ".", "."],
          ]
        }
      },
      {
        type = "metric", x = 12, y = 0, width = 12, height = 6
        properties = {
          title   = "Response time p95 (seconds)"
          region  = var.region
          period  = 60
          metrics = [["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", data.aws_lb.app.arn_suffix, { stat = "p95" }]]
        }
      },
      {
        type = "metric", x = 0, y = 6, width = 8, height = 6
        properties = {
          title   = "Healthy containers"
          region  = var.region
          stat    = "Minimum"
          period  = 60
          metrics = [["AWS/ApplicationELB", "HealthyHostCount", "TargetGroup", data.aws_lb_target_group.app.arn_suffix, "LoadBalancer", data.aws_lb.app.arn_suffix]]
        }
      },
      {
        type = "metric", x = 8, y = 6, width = 8, height = 6
        properties = {
          title   = "ECS CPU and memory %"
          region  = var.region
          stat    = "Average"
          period  = 300
          metrics = [["AWS/ECS", "CPUUtilization", "ClusterName", local.cluster, "ServiceName", local.service], [".", "MemoryUtilization", ".", ".", ".", "."]]
        }
      },
      {
        type = "metric", x = 16, y = 6, width = 8, height = 6
        properties = {
          title   = "Database CPU % and connections"
          region  = var.region
          period  = 300
          stat    = "Average"
          metrics = [["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", data.aws_db_instance.portal.db_instance_identifier], [".", "DatabaseConnections", ".", "."]]
        }
      },
      {
        type = "alarm", x = 0, y = 12, width = 24, height = 4
        properties = {
          title = "Alarms"
          alarms = [
            aws_cloudwatch_metric_alarm.no_healthy_targets.arn,
            aws_cloudwatch_metric_alarm.target_5xx.arn,
            aws_cloudwatch_metric_alarm.db_failures.arn,
            aws_cloudwatch_metric_alarm.slow.arn,
          ]
        }
      },
    ]
  })
}
