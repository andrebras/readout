CREATE DATABASE IF NOT EXISTS readout;

CREATE TABLE IF NOT EXISTS readout.telemetry (
  project_id UInt64,
  environment LowCardinality(String),
  signal LowCardinality(String),
  occurred_at DateTime64(3, 'UTC'),
  received_at DateTime64(3, 'UTC') DEFAULT now64(3),
  event_id UUID DEFAULT generateUUIDv4(),
  service LowCardinality(String),
  version LowCardinality(String),
  pod LowCardinality(String),
  route LowCardinality(String),
  status UInt16,
  severity LowCardinality(String),
  name String,
  body String,
  trace_id String,
  span_id String,
  parent_span_id String,
  duration_ms Float64,
  value Float64,
  metric_count UInt64,
  metric_bounds Array(Float64),
  metric_buckets Array(UInt64),
  attributes String
)
ENGINE = MergeTree
PARTITION BY toDate(occurred_at)
ORDER BY (project_id, environment, signal, service, occurred_at, event_id)
TTL occurred_at + INTERVAL 14 DAY DELETE;
