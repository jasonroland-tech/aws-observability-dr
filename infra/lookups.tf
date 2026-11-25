# This stack watches what aws-app-platform built. It finds everything by name, so the two
# stacks stay independent: you can destroy and rebuild the platform without touching this code.
data "aws_lb" "app" {
  name = "${var.name}-alb"
}

data "aws_lb_target_group" "app" {
  name = "${var.name}-app"
}

data "aws_db_instance" "portal" {
  db_instance_identifier = "${var.name}-portal"
}

locals {
  cluster = var.name
  service = "patient-portal"
}
