#!/usr/bin/env python3
"""Send a reproducible synthetic Rails rollout through an OTLP Collector."""

import argparse
import json
import random
import time
import urllib.request
from collections import defaultdict

BASE = "58a51d27cd469fe102b3311fcc1843c38f4d0c87"
CANARY = "c9bae27aea69c30f62caf719be92a7d919e6a10c"
BOUNDS = [0.05, 0.1, 0.2, 0.4, 0.75, 1.5]


def value(item):
    if isinstance(item, int):
        return {"intValue": str(item)}
    return {"stringValue": item}


def attrs(**items):
    return [{"key": name, "value": value(item)} for name, item in items.items()]


def resource(version, pod, service="rails-storefront"):
    return {
        "attributes": attrs(
            **{
                "service.name": service,
                "service.version": version,
                "k8s.pod.name": pod,
                "deployment.environment.name": "production",
            }
        )
    }


def ts(seconds):
    return str(int(seconds * 1_000_000_000))


def span(trace_id, span_id, when, duration, name, kind, attributes, parent=None):
    item = {
        "traceId": trace_id,
        "spanId": span_id,
        "name": name,
        "kind": kind,
        "startTimeUnixNano": ts(when),
        "endTimeUnixNano": ts(when + duration),
        "attributes": attrs(**attributes),
    }
    if parent:
        item["parentSpanId"] = parent
    return item


def log(trace_id, span_id, when, message, status, attributes):
    return {
        "timeUnixNano": ts(when),
        "severityText": "ERROR" if status >= 500 else "WARN" if status == 429 else "INFO",
        "eventName": "rails.request.completed",
        "body": {"stringValue": message},
        "attributes": attrs(**attributes),
        "traceId": trace_id,
        "spanId": span_id,
    }


def send(endpoint, signal, items):
    resource_key, scope_key, entries_key = {
        "logs": ("resourceLogs", "scopeLogs", "logRecords"),
        "traces": ("resourceSpans", "scopeSpans", "spans"),
        "metrics": ("resourceMetrics", "scopeMetrics", "metrics"),
    }[signal]
    batch = []
    for (revision, pod, service), records in items.items():
        for start in range(0, len(records), 96):
            batch.append(
                {
                    "resource": resource(revision, pod, service),
                    scope_key: [{"scope": {"name": "readout.demo"}, entries_key: records[start : start + 96]}],
                }
            )
    for start in range(0, len(batch), 2):
        data = json.dumps({resource_key: batch[start : start + 2]}).encode()
        request = urllib.request.Request(
            f"{endpoint}/v1/{signal}", data=data, headers={"Content-Type": "application/json"}
        )
        with urllib.request.urlopen(request, timeout=15) as result:
            reply = json.load(result)
            details = reply.get("partialSuccess", {})
            if any(int(details.get(key, 0)) for key in ("rejectedLogRecords", "rejectedSpans", "rejectedDataPoints")):
                raise RuntimeError(f"Collector rejected telemetry: {details}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--endpoint", default="http://127.0.0.1:4318")
    args = parser.parse_args()
    rng = random.Random(31)
    runtime_rng = random.Random(11)
    now = time.time()
    base = int(now // 60) * 60 - 44 * 60
    logs, traces, metrics = (defaultdict(list) for _ in range(3))
    service = "rails-storefront"
    for minute in range(44):
        distributions = defaultdict(list)
        for index in range(45 if minute % 5 == 0 else 31 + rng.randrange(19)):
            newer = minute >= 25 and index % 3 == 0
            key = (CANARY if newer else BASE, "web-canary-b" if newer else f"web-main-{index % 2 + 1}", service)
            when = base + minute * 60 + (index + 1) * 0.75
            status = 200
            roll = rng.random()
            if newer and 31 <= minute < 41:
                status = 500 if roll < 0.07 else 429 if roll < 0.24 else 200
            elif roll < 0.008:
                status = 500
            duration = (0.08 + rng.random() * 0.21) * (2.4 if newer and minute >= 31 else 1)
            route = "/api/publications" if index % 4 else "/api/publish"
            attr = {"http.route": route, "http.response.status_code": status}
            if status == 429:
                attr["readout.throttle.rule"] = "publication_write_limit"
            trace_id = f"{rng.getrandbits(128):032x}"
            span_id = f"{rng.getrandbits(64):016x}"
            distributions[key, route, status].append(duration)
            caption = {
                200: "Request completed",
                429: "Publication rate limit reached",
                500: "Database pool checkout timed out",
            }[status]
            error_attributes = (
                {
                    "exception.type": "ActiveRecord::ConnectionTimeoutError",
                    "exception.message": "Database pool checkout timed out",
                    "exception.stacktrace": "/srv/store/app/services/publications/lookup.rb:48:in `call'",
                }
                if status == 500
                else {}
            )
            logs[key].append(log(trace_id, span_id, when, caption, status, {**attr, **error_attributes}))
            if status != 200 or index % 8 == 0:
                root_span = span(trace_id, span_id, when, duration, f"POST {route}", 2, attr)
                if error_attributes:
                    root_span["events"] = [
                        {"name": "exception", "timeUnixNano": ts(when + 0.01), "attributes": attrs(**error_attributes)}
                    ]
                traces[key].append(root_span)
                database_span = f"{rng.getrandbits(64):016x}"
                traces[key].append(
                    span(
                        trace_id,
                        database_span,
                        when + 0.013,
                        duration * 0.7,
                        "ActiveRecord connection checkout",
                        1,
                        {"db.system.name": "postgresql"},
                        span_id,
                    )
                )
        for (key, route, status), durations in distributions.items():
            bucket_counts = [0] * (len(BOUNDS) + 1)
            for duration in durations:
                bucket_counts[next((i for i, bound in enumerate(BOUNDS) if duration <= bound), len(BOUNDS))] += 1
            metrics[key].append(
                {
                    "name": "http.server.request.duration",
                    "unit": "s",
                    "histogram": {
                        "aggregationTemporality": 1,
                        "dataPoints": [
                            {
                                "timeUnixNano": ts(base + minute * 60 + 50),
                                "startTimeUnixNano": ts(base + minute * 60),
                                "attributes": attrs(**{"http.route": route, "http.response.status_code": status}),
                                "count": str(len(durations)),
                                "sum": sum(durations),
                                "explicitBounds": BOUNDS,
                                "bucketCounts": [str(count) for count in bucket_counts],
                            }
                        ],
                    },
                }
            )
        for pod in ("web-main-1", "web-main-2", "web-canary-b" if minute >= 25 else "web-main-3"):
            key = (CANARY if pod == "web-canary-b" else BASE, pod, service)
            for name, size in (
                (
                    "k8s.pod.memory.working_set",
                    (480 + rng.randrange(60) + max(minute - 25, 0) * (16 if pod == "web-canary-b" else 0)) * 1024**2,
                ),
                ("k8s.pod.memory_limit", 1024**3),
            ):
                metrics[key].append(
                    {
                        "name": name,
                        "unit": "By",
                        "gauge": {
                            "dataPoints": [
                                {
                                    "timeUnixNano": ts(base + minute * 60),
                                    "asInt": str(size),
                                }
                            ]
                        },
                    }
                )
            for name, unit, amount in (
                ("k8s.pod.cpu.usage", "{cpu}", 0.1 + runtime_rng.random() * 0.6),
                ("process.memory.usage", "By", 350 * 1024**2 + runtime_rng.randrange(1024**2)),
                ("ruby.gc.heap.live_slots", "{slot}", 92000 + runtime_rng.randrange(16000)),
                ("ruby.gc.duration", "s", 0.004 + runtime_rng.random() * 0.010),
                ("k8s.container.restart_count", "{restart}", 1 if pod == "web-canary-b" and minute >= 39 else 0),
                ("readout.k8s.container.oom.events", "{event}", 1 if pod == "web-canary-b" and minute == 39 else 0),
            ):
                metrics[key].append(
                    {
                        "name": name,
                        "unit": unit,
                        "gauge": {
                            "dataPoints": [
                                {
                                    "timeUnixNano": ts(base + minute * 60),
                                    "asDouble": amount,
                                }
                            ]
                        },
                    }
                )
        for name, unit, value in (
            ("readout.instance.memory.usage", "By", 500 * 1024**2),
            ("readout.instance.memory.limit", "By", 1024**3),
            ("readout.instance.cpu.utilization", "1", 0.25),
            ("solid_queue.queue.ready", "{job}", 17),
            ("solid_queue.queue.oldest_ready_age", "s", 90),
            ("solid_queue.queue.failed", "{job}", 2),
        ):
            metrics[BASE, "jobs-machine-1", "rails-jobs"].append(
                {
                    "name": name,
                    "unit": unit,
                    "gauge": {
                        "dataPoints": [
                            {
                                "timeUnixNano": ts(base + minute * 60),
                                "asDouble": value,
                                "attributes": attrs(**{"messaging.destination.name": "default"})
                                if name.startswith("solid_queue.")
                                else [],
                            }
                        ]
                    },
                }
            )
        for queue in ("default", "publications"):
            for name, amount in (
                ("sidekiq.queue.size", runtime_rng.randrange(5, 65)),
                ("sidekiq.queue.latency", runtime_rng.randrange(1, 23)),
                ("sidekiq.jobs.processed", runtime_rng.randrange(20, 70)),
                ("sidekiq.jobs.failed", runtime_rng.randrange(5)),
                ("sidekiq.jobs.retried", runtime_rng.randrange(9)),
                ("sidekiq.job.duration.p95", runtime_rng.randrange(90, 670)),
            ):
                metrics[BASE, "jobs-main-1", "rails-jobs"].append(
                    {
                        "name": name,
                        "gauge": {
                            "dataPoints": [
                                {
                                    "timeUnixNano": ts(base + minute * 60),
                                    "asInt": str(amount),
                                    "attributes": attrs(**{"messaging.destination.name": queue}),
                                }
                            ]
                        },
                    }
                )
    for minute, version, kind, pod in ((1, BASE, "Full rollout", "web-main-1"), (25, CANARY, "Canary", "web-canary-b")):
        logs[version, pod, service].append(
            {
                "timeUnixNano": ts(base + minute * 60),
                "eventName": "deployment.completed",
                "body": {"stringValue": kind + " completed"},
                "attributes": attrs(**{"readout.rollout.kind": kind}),
            }
        )
    send(args.endpoint, "metrics", metrics)
    send(args.endpoint, "traces", traces)
    send(args.endpoint, "logs", logs)
    print("Sent synthetic Rails requests, logs, traces, releases, and runtime metrics through OTLP.")


if __name__ == "__main__":
    main()
