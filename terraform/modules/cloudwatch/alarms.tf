###########################################
## CLOUDWATCH ALARMS
###########################################

# Alarms for Redis (per node), Aurora (per instance) and the ALB. Thresholds: tune from observed load.
locals {
  # One entry per node: <name>-<shard 0001..>-<node 001..>  (generated, not hard-coded)
  redis_node_ids = [
    for p in setproduct(range(1, var.num_node_groups + 1), range(1, var.replicas_per_node_group + 2)) :
    format("%s-%04d-%03d", var.naming_prefix, p[0], p[1])
  ]

  redis_alarms = {
    cpu = {
      metric  = "EngineCPUUtilization", stat = "Average", threshold = 75, comparison = "GreaterThanThreshold"
      periods = 2, desc = "Redis engine CPU utilization is high"
    }
    memory = {
      metric  = "DatabaseMemoryUsagePercentage", stat = "Average", threshold = 80, comparison = "GreaterThanThreshold"
      periods = 2, desc = "Redis memory utilization is high"
    }
    connections = {
      metric  = "CurrConnections", stat = "Average", threshold = 1000, comparison = "GreaterThanThreshold"
      periods = 2, desc = "Redis connection count is high"
    }
    evictions = {
      metric  = "Evictions", stat = "Sum", threshold = 0, comparison = "GreaterThanThreshold"
      periods = 3, desc = "Redis is evicting keys: the dataset exceeds memory"
    }
    replication_lag = {
      metric  = "ReplicationLag", stat = "Maximum", threshold = 30, comparison = "GreaterThanThreshold"
      periods = 2, desc = "Redis replica is falling behind (seconds)"
    }
    swap = {
      metric  = "SwapUsage", stat = "Average", threshold = 52428800, comparison = "GreaterThanThreshold"
      periods = 2, desc = "Redis node is swapping (memory pressure)"
    }
  }

  redis_alarm_matrix = {
    for p in setproduct(keys(local.redis_alarms), local.redis_node_ids) :
    "${p[0]}-${p[1]}" => { alarm = p[0], node = p[1] }
  }

  aurora_alarms = {
    cpu = {
      metric = "CPUUtilization", stat = "Average", threshold = 80, comparison = "GreaterThanThreshold"
      desc   = "Aurora instance CPU utilization is high"
    }
    connections = {
      metric = "DatabaseConnections", stat = "Average", threshold = 500, comparison = "GreaterThanThreshold"
      desc   = "Aurora connection count is high (tune to the instance class)"
    }
    memory = {
      metric = "FreeableMemory", stat = "Average", threshold = 536870912, comparison = "LessThanThreshold" # 512 MiB
      desc   = "Aurora freeable memory is low"
    }
    replica_lag = {
      metric = "AuroraReplicaLag", stat = "Maximum", threshold = 1000, comparison = "GreaterThanThreshold" # ms
      desc   = "Aurora reader lag is high (readers return stale data)"
    }
  }

  aurora_alarm_matrix = {
    for p in setproduct(keys(local.aurora_alarms), var.aurora_instance_ids_planned) :
    "${p[0]}-${p[1]}" => { alarm = p[0], instance = p[1] }
  }
}

resource "aws_cloudwatch_metric_alarm" "redis" {
  for_each = local.redis_alarm_matrix

  alarm_name          = "redis-${each.value.alarm}-${each.value.node}"
  alarm_description   = local.redis_alarms[each.value.alarm].desc
  namespace           = "AWS/ElastiCache"
  metric_name         = local.redis_alarms[each.value.alarm].metric
  statistic           = local.redis_alarms[each.value.alarm].stat
  period              = 300
  evaluation_periods  = local.redis_alarms[each.value.alarm].periods
  threshold           = local.redis_alarms[each.value.alarm].threshold
  comparison_operator = local.redis_alarms[each.value.alarm].comparison
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alerts_topic_arn]
  # ok_actions          = [var.alerts_topic_arn]

  dimensions = {
    CacheClusterId = each.value.node
  }

  depends_on = [var.elasticache_replication_group_redis]
}

resource "aws_cloudwatch_metric_alarm" "aurora" {
  for_each = local.aurora_alarm_matrix

  alarm_name          = "aurora-${each.value.alarm}-${each.value.instance}"
  alarm_description   = local.aurora_alarms[each.value.alarm].desc
  namespace           = "AWS/RDS"
  metric_name         = local.aurora_alarms[each.value.alarm].metric
  statistic           = local.aurora_alarms[each.value.alarm].stat
  period              = 300
  evaluation_periods  = 2
  threshold           = local.aurora_alarms[each.value.alarm].threshold
  comparison_operator = local.aurora_alarms[each.value.alarm].comparison
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alerts_topic_arn]
  # ok_actions          = [var.alerts_topic_arn]

  dimensions = {
    DBInstanceIdentifier = each.value.instance
  }

  depends_on = [var.rds_cluster_instance_aurora]
}

resource "aws_cloudwatch_metric_alarm" "alb_unhealthy_hosts" {
  alarm_name          = "alb-unhealthy-hosts-${var.naming_prefix}"
  alarm_description   = "At least one ALB target is unhealthy"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "UnHealthyHostCount"
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 3
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alerts_topic_arn]
  # ok_actions          = [var.alerts_topic_arn]

  dimensions = {
    LoadBalancer = var.lb_app_arn_suffix
    TargetGroup  = var.lb_target_group_app_arn_suffix
  }
}

resource "aws_cloudwatch_metric_alarm" "alb_target_5xx" {
  alarm_name          = "alb-target-5xx-${var.naming_prefix}"
  alarm_description   = "Application targets are returning 5xx responses"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_Target_5XX_Count"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 10
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alerts_topic_arn]
  # ok_actions          = [var.alerts_topic_arn]

  dimensions = {
    LoadBalancer = var.lb_app_arn_suffix
  }
}

resource "aws_cloudwatch_metric_alarm" "alb_elb_5xx" {
  alarm_name          = "alb-elb-5xx-${var.naming_prefix}"
  alarm_description   = "The load balancer cannot reach or serve from targets"
  namespace           = "AWS/ApplicationELB"
  metric_name         = "HTTPCode_ELB_5XX_Count"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 3
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [var.alerts_topic_arn]
  # ok_actions          = [var.alerts_topic_arn]

  dimensions = {
    LoadBalancer = var.lb_app_arn_suffix
  }
}
