# ---------- AWS Backup: daily database backups, copied to a second region ----------
resource "aws_backup_vault" "primary" {
  name = "lakeview-primary"
}

resource "aws_backup_vault" "dr" {
  provider = aws.dr
  name     = "lakeview-dr"
}

resource "aws_backup_plan" "portal" {
  name = "lakeview-portal-daily"

  rule {
    rule_name         = "daily-with-dr-copy"
    target_vault_name = aws_backup_vault.primary.name
    schedule          = "cron(0 9 * * ? *)" # 3 AM Central (09:00 UTC in winter)
    start_window      = 60
    completion_window = 180

    lifecycle {
      delete_after = 7 # lab; a hospital would keep years, per its retention policy
    }

    copy_action {
      destination_vault_arn = aws_backup_vault.dr.arn
      lifecycle {
        delete_after = 7
      }
    }
  }
}

resource "aws_iam_role" "backup" {
  name = "lakeview-backup"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "backup.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "backup" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForBackup"
}

resource "aws_iam_role_policy_attachment" "restore" {
  role       = aws_iam_role.backup.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSBackupServiceRolePolicyForRestores"
}

resource "aws_backup_selection" "portal_db" {
  name         = "portal-database"
  plan_id      = aws_backup_plan.portal.id
  iam_role_arn = aws_iam_role.backup.arn
  resources    = [data.aws_db_instance.portal.db_instance_arn]
}
