output "dashboard_url" {
  value = "https://${var.region}.console.aws.amazon.com/cloudwatch/home?region=${var.region}#dashboards/dashboard/${aws_cloudwatch_dashboard.portal.dashboard_name}"
}

output "start_backup_now" {
  value = "aws backup start-backup-job --backup-vault-name ${aws_backup_vault.primary.name} --resource-arn ${data.aws_db_instance.portal.db_instance_arn} --iam-role-arn ${aws_iam_role.backup.arn}"
}

output "dr_vault_arn" {
  value = aws_backup_vault.dr.arn
}

output "backup_role_arn" {
  value = aws_iam_role.backup.arn
}
