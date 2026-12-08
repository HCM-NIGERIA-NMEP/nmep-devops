# Night / weekend scale-down of the EKS managed node group (times in IST).
#
#   Mon-Fri 22:30  karpenter-scale-down CronJob (config-as-code/karpenter-night-scaler) empties Karpenter
#   Mon-Fri 23:00  managed node group ASG -> 0/0/0            (below)
#   Mon-Fri 12:45  managed node group ASG -> min/desired/max  (below)
#   Mon-Fri 13:15  karpenter-scale-up CronJob restores Karpenter NodePool limits
#
# Nothing runs on Saturday or Sunday, so Friday night's scale-down lasts until Monday 12:45/13:15.
# The CronJobs run on the managed node group, so these times must stay inside the CronJob window.

variable "enable_night_scaler" {
  description = "Scale the managed node group to 0 at night on weekdays and for the whole weekend."
  type        = bool
  default     = true
}

locals {
  night_scaler_asg_name = try(module.eks_managed_node_group.node_group_autoscaling_group_names[0], null)
}

resource "aws_autoscaling_schedule" "night_scale_down" {
  count                  = var.enable_night_scaler ? 1 : 0
  scheduled_action_name  = "${var.cluster_name}-night-scale-down"
  autoscaling_group_name = local.night_scaler_asg_name
  recurrence             = "40 22 * * 1-5"
  time_zone              = "Asia/Kolkata"
  min_size               = 0
  max_size               = 0
  desired_capacity       = 0
}

resource "aws_autoscaling_schedule" "day_scale_up" {
  count                  = var.enable_night_scaler ? 1 : 0
  scheduled_action_name  = "${var.cluster_name}-day-scale-up"
  autoscaling_group_name = local.night_scaler_asg_name
  recurrence             = "0 13 * * 1-5"
  time_zone              = "Asia/Kolkata"
  min_size               = var.min_worker_nodes
  max_size               = var.max_worker_nodes
  desired_capacity       = var.desired_worker_nodes
}
