# Night / weekend stop of the RDS Postgres instance (times in IST), via EventBridge Scheduler.
# No Lambda: Scheduler calls the RDS API directly (universal target aws-sdk:rds:*).
#
#   Mon-Fri 23:15  StopDBInstance   (after Karpenter 22:30 and node group 23:00 scale-down)
#   Mon-Fri 12:15  StartDBInstance  (~30 min before node group 12:45, so the DB is up when pods start)
#
# Nothing runs on Saturday or Sunday, so Friday night's stop lasts until Monday 12:15.
# RDS auto-starts a stopped instance after 7 days; that never happens with this schedule.

variable "enable_db_scheduler" {
  description = "Stop the RDS instance at night on weekdays and for the whole weekend."
  type        = bool
  default     = true
}

resource "aws_iam_role" "db_scheduler" {
  count = var.enable_db_scheduler ? 1 : 0
  name  = "${var.cluster_name}-db-scheduler"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "scheduler.amazonaws.com" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = { "aws:SourceAccount" = data.aws_caller_identity.current.account_id }
      }
    }]
  })
}

resource "aws_iam_role_policy" "db_scheduler" {
  count = var.enable_db_scheduler ? 1 : 0
  name  = "${var.cluster_name}-db-start-stop"
  role  = aws_iam_role.db_scheduler[0].id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["rds:StopDBInstance", "rds:StartDBInstance"]
      Resource = module.db.db_instance_arn
    }]
  })
}

resource "aws_scheduler_schedule" "db_night_stop" {
  count                        = var.enable_db_scheduler ? 1 : 0
  name                         = "${var.cluster_name}-db-night-stop"
  schedule_expression          = "cron(0 23 ? * MON-FRI *)"
  schedule_expression_timezone = "Asia/Kolkata"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:rds:stopDBInstance"
    role_arn = aws_iam_role.db_scheduler[0].arn
    input    = jsonencode({ DbInstanceIdentifier = module.db.db_instance_identifier })

    retry_policy {
      maximum_retry_attempts = 3
    }
  }
}

resource "aws_scheduler_schedule" "db_day_start" {
  count                        = var.enable_db_scheduler ? 1 : 0
  name                         = "${var.cluster_name}-db-day-start"
  schedule_expression          = "cron(45 12 ? * MON-FRI *)"
  schedule_expression_timezone = "Asia/Kolkata"

  flexible_time_window {
    mode = "OFF"
  }

  target {
    arn      = "arn:aws:scheduler:::aws-sdk:rds:startDBInstance"
    role_arn = aws_iam_role.db_scheduler[0].arn
    input    = jsonencode({ DbInstanceIdentifier = module.db.db_instance_identifier })

    retry_policy {
      maximum_retry_attempts = 3
    }
  }
}
