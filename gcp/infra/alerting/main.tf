# GCP Alerting
#
# Alerts go to Discord through kestrel:
#
#   budget and alert policies -> alerts topic (baseline) -> push subscription
#   -> https://kestrel.mklv.tech/api/alert -> Discord
#
# The push carries an OIDC token from the alerts-push account. kestrel accepts
# only that account and audience (gcp/apps/kestrel sets both in its config).

locals {
  alerts_topic_id = "projects/${local.project_id}/topics/alerts"
  # The custom domain is known before kestrel exists, unlike its run.app URL.
  push_endpoint_url = "https://kestrel.mklv.tech/api/alert"

  # Thresholds. See the comment on each policy for the reason.
  request_surge_count = 2000
  public_egress_bytes = 3 * 1000 * 1000 * 1000
}

data "google_project" "main" {
  project_id = local.project_id
}

# Push

resource "google_service_account" "alerts_push" {
  account_id   = "alerts-push"
  description  = "Signs the OIDC token of the alerts push to kestrel"
  display_name = "Alerts push"
  project      = local.project_id
}

# Pub/Sub mints the OIDC token as the push account.
resource "google_service_account_iam_member" "pubsub_token_creator" {
  member             = "serviceAccount:service-${data.google_project.main.number}@gcp-sa-pubsub.iam.gserviceaccount.com"
  role               = "roles/iam.serviceAccountTokenCreator"
  service_account_id = google_service_account.alerts_push.name
}

resource "google_pubsub_subscription" "alerts_kestrel" {
  name    = "alerts-kestrel"
  project = local.project_id
  topic   = local.alerts_topic_id

  ack_deadline_seconds       = 60
  message_retention_duration = "86400s"

  # A subscription with no activity expires after 31 days by default. This one
  # is quiet for months at a time.
  expiration_policy {
    ttl = ""
  }

  push_config {
    push_endpoint = local.push_endpoint_url

    oidc_token {
      audience              = local.push_endpoint_url
      service_account_email = google_service_account.alerts_push.email
    }
  }

  retry_policy {
    maximum_backoff = "600s"
    minimum_backoff = "10s"
  }

  depends_on = [google_service_account_iam_member.pubsub_token_creator]
}

# Notification channel

resource "google_monitoring_notification_channel" "alerts_topic" {
  description  = "The alerts topic, pushed to kestrel and posted to Discord"
  display_name = "Discord through kestrel"
  project      = local.project_id
  type         = "pubsub"

  labels = {
    topic = local.alerts_topic_id
  }
}

# Cloud Monitoring makes this account when the first Pub/Sub channel exists.
resource "google_pubsub_topic_iam_member" "monitoring_publisher" {
  member  = "serviceAccount:service-${data.google_project.main.number}@gcp-sa-monitoring-notification.iam.gserviceaccount.com"
  project = local.project_id
  role    = "roles/pubsub.publisher"
  topic   = local.alerts_topic_id

  depends_on = [google_monitoring_notification_channel.alerts_topic]
}

# Rate limit

# project-standards web/ratelimit logs "rate limit" once when a client IP goes
# over its limit. The metric counts those lines per service.
resource "google_logging_metric" "rate_limit" {
  description = "A client IP went over the rate limit of a service"
  name        = "rate_limit"
  project     = local.project_id

  filter = "resource.type=\"cloud_run_revision\" AND jsonPayload.msg=\"rate limit\""

  label_extractors = {
    service = "EXTRACT(resource.labels.service_name)"
  }

  metric_descriptor {
    metric_kind = "DELTA"
    unit        = "1"
    value_type  = "INT64"

    labels {
      description = "The Cloud Run service"
      key         = "service"
      value_type  = "STRING"
    }
  }
}

# Any rate-limited client is worth a look: a person does not reach the limit,
# so the client is a crawler or a script. The incident closes after 30 minutes
# with no new rate-limited client.
resource "google_monitoring_alert_policy" "rate_limit" {
  combiner              = "OR"
  display_name          = "Rate limit"
  notification_channels = [google_monitoring_notification_channel.alerts_topic.id]
  project               = local.project_id

  alert_strategy {
    auto_close = "1800s"
  }

  conditions {
    display_name = "A client IP is rate limited"

    # evaluation_missing_data needs a non-zero duration. One minute adds little
    # delay to a window of 5 minutes or more.
    condition_threshold {
      comparison              = "COMPARISON_GT"
      duration                = "60s"
      evaluation_missing_data = "EVALUATION_MISSING_DATA_INACTIVE"
      filter                  = "resource.type=\"cloud_run_revision\" AND metric.type=\"logging.googleapis.com/user/${google_logging_metric.rate_limit.name}\""
      threshold_value         = 0

      aggregations {
        alignment_period     = "300s"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["metric.label.service"]
        per_series_aligner   = "ALIGN_SUM"
      }
    }
  }

  documentation {
    content   = "A client IP went over the rate limit of $${metric.label.service}. Search the service's logs for \"rate limit\" to see the IP and user agent."
    mime_type = "text/markdown"
    subject   = "Rate limit on $${metric.label.service}"
  }
}

# Request surge

# The rate limit stops one IP. A crawler on many IPs gets past it, so this
# watches the total. The busiest service, the gallery, gets under 200 requests
# an hour from people; ClaudeBot sent 30,000 an hour. 2,000 an hour is 10 times
# the normal peak and well below a crawl.
resource "google_monitoring_alert_policy" "request_surge" {
  combiner              = "OR"
  display_name          = "Request surge"
  notification_channels = [google_monitoring_notification_channel.alerts_topic.id]
  project               = local.project_id

  alert_strategy {
    auto_close = "3600s"
  }

  conditions {
    display_name = "More than ${local.request_surge_count} requests in an hour"

    # evaluation_missing_data needs a non-zero duration. One minute adds little
    # delay to a window of 5 minutes or more.
    condition_threshold {
      comparison              = "COMPARISON_GT"
      duration                = "60s"
      evaluation_missing_data = "EVALUATION_MISSING_DATA_INACTIVE"
      filter                  = "resource.type=\"cloud_run_revision\" AND metric.type=\"run.googleapis.com/request_count\""
      threshold_value         = local.request_surge_count

      aggregations {
        alignment_period     = "3600s"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["resource.label.service_name"]
        per_series_aligner   = "ALIGN_SUM"
      }
    }
  }

  documentation {
    content   = "$${resource.label.service_name} got more than ${local.request_surge_count} requests in an hour. Check the request logs for the user agents and IPs."
    mime_type = "text/markdown"
    subject   = "Request surge on $${resource.label.service_name}"
  }
}

# Public bucket egress

# Every public bucket: the cloud-run-app module names them mklv-<app>-public,
# so a new one is covered with no change here. Cloud Storage egress is free up
# to 100 GB a month. 3 GB in a day is a pace of 90 GB a month, so this warns
# before the free tier runs out. mklv-keyforge-cards-public sends about 3 GB a
# month today.
resource "google_monitoring_alert_policy" "public_bucket_egress" {
  combiner              = "OR"
  display_name          = "Public bucket egress"
  notification_channels = [google_monitoring_notification_channel.alerts_topic.id]
  project               = local.project_id

  alert_strategy {
    auto_close = "86400s"
  }

  conditions {
    display_name = "More than 3 GB sent in a day"

    # evaluation_missing_data needs a non-zero duration. One minute adds little
    # delay to a window of 5 minutes or more.
    condition_threshold {
      comparison              = "COMPARISON_GT"
      duration                = "60s"
      evaluation_missing_data = "EVALUATION_MISSING_DATA_INACTIVE"
      filter                  = "resource.type=\"gcs_bucket\" AND metric.type=\"storage.googleapis.com/network/sent_bytes_count\" AND resource.label.bucket_name=ends_with(\"-public\")"
      threshold_value         = local.public_egress_bytes

      aggregations {
        alignment_period     = "86400s"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["resource.label.bucket_name"]
        per_series_aligner   = "ALIGN_SUM"
      }
    }
  }

  documentation {
    content   = "$${resource.label.bucket_name} sent more than 3 GB in a day. Cloud Storage egress is free up to 100 GB a month."
    mime_type = "text/markdown"
    subject   = "Egress on $${resource.label.bucket_name}"
  }
}
