# Self-monitoring

With `metrics.enabled` and `metrics.selfMonitoring.enabled` (default), Alloy's
own metrics are scraped from `prometheus.exporter.self` and sent to Mimir with
`job="integrations/alloy"` and `instance=<pod name>`.

Component, remote write and Loki write metric names below are taken from the
Alloy v1.22.0 documentation. Queries marked "verify" use names that were not
found in that documentation (configuration load, process resources, embedded
OpenTelemetry collector): confirm them on the deployed version via
`kubectl port-forward svc/<fullname> 12345` and `curl localhost:12345/metrics`.

```promql
# Components not healthy
sum by (instance) (alloy_component_controller_running_components{health_type!="healthy"})

# Configuration reload failed (verify)
alloy_config_last_load_successful == 0

# Remote write: failed and dropped samples
sum by (instance) (rate(prometheus_remote_storage_samples_failed_total[5m]))
sum by (instance) (rate(prometheus_remote_storage_samples_dropped_total[5m]))
# Remote write: pending samples / retries
sum by (instance) (prometheus_remote_storage_samples_pending)
sum by (instance) (rate(prometheus_remote_storage_samples_retries_total[5m]))

# Loki write: dropped entries and retries
sum by (instance, reason) (rate(loki_write_dropped_entries_total[5m]))
sum by (instance) (rate(loki_write_batch_retries_total[5m]))

# OTLP exporter (verify names on your version)
sum by (instance) (rate(otelcol_exporter_send_failed_spans_total[5m]))
max by (instance) (otelcol_exporter_queue_size / otelcol_exporter_queue_capacity)

# Failed scrape targets
count by (job) (up == 0)

# Resource usage (verify)
rate(alloy_resources_process_cpu_seconds_total[5m])
alloy_resources_process_resident_memory_bytes
```

Authentication errors appear as failed requests (`..._failed_total`) together
with HTTP 401/403 in the Alloy logs.
