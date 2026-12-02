#!/usr/bin/env python3
"""Sample CPU and memory on a Fly Machine or in a Linux cgroup v2 container."""

import argparse
import http.client
import json
import os
import socket
import time
import urllib.parse
from pathlib import Path


def machine_sample(proc):
    with (proc / "stat").open() as source:
        ticks = [int(value) for value in source.readline().split()[1:9]]
    with (proc / "meminfo").open() as source:
        memory = {line.split(":")[0]: int(line.split()[1]) * 1024 for line in source}
    total = sum(ticks)
    return total - ticks[3] - ticks[4], total, 1, memory["MemTotal"] - memory["MemAvailable"], memory["MemTotal"]


def container_sample(cgroup):
    quota, period = (cgroup / "cpu.max").read_text().split()
    affinity = len(os.sched_getaffinity(0))
    cores = affinity if quota == "max" else min(affinity, int(quota) / int(period))
    cpu = dict(line.split() for line in (cgroup / "cpu.stat").read_text().splitlines())
    used = int((cgroup / "memory.current").read_text())
    cap = (cgroup / "memory.max").read_text().strip()
    return int(cpu["usage_usec"]), time.monotonic_ns() / 1000, cores, used, None if cap == "max" else int(cap)


def attribute(key, value):
    return {"key": key, "value": {"stringValue": value}}


def export(endpoint, resource, metrics):
    now = str(time.time_ns())
    serialized = [
        {"name": name, "unit": unit, "gauge": {"dataPoints": [{"timeUnixNano": now, "asDouble": value}]}}
        for name, unit, value in metrics
        if value is not None
    ]
    payload = {
        "resourceMetrics": [
            {
                "resource": {"attributes": [attribute(key, value) for key, value in resource.items()]},
                "scopeMetrics": [{"scope": {"name": "readout.linux"}, "metrics": serialized}],
            }
        ]
    }
    headers = {"Content-Type": "application/json"}
    if token := os.environ.get("READOUT_COLLECTOR_TOKEN"):
        headers["Authorization"] = f"Bearer {token}"
    url = urllib.parse.urlsplit(endpoint)
    connection_type = http.client.HTTPSConnection if url.scheme == "https" else http.client.HTTPConnection
    connection = connection_type(url.hostname, url.port, timeout=8)
    try:
        connection.request("POST", url.path, body=json.dumps(payload), headers=headers)
        response = connection.getresponse()
        if not 200 <= response.status < 300:
            raise RuntimeError(f"Collector returned HTTP {response.status}")
        body = response.read(65_536)
    finally:
        connection.close()
    partial = json.loads(body).get("partialSuccess", {}) if body else {}
    if int(partial.get("rejectedDataPoints", 0)):
        raise RuntimeError("Collector rejected instance data points")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scope", choices=["machine", "container"])
    parser.add_argument("--interval", type=float, default=5)
    options = parser.parse_args()
    if not 1 <= options.interval <= 60:
        parser.error("--interval must be between 1 and 60 seconds")

    endpoint = os.environ["OTEL_EXPORTER_OTLP_METRICS_ENDPOINT"]
    url = urllib.parse.urlsplit(endpoint)
    if not url.hostname or not url.path or url.query or url.username or url.password or url.fragment:
        parser.error("Use a full Collector metrics endpoint URL")
    if not (url.scheme == "https" or (url.scheme == "http" and url.hostname in ("localhost", "127.0.0.1"))):
        parser.error("Use an HTTPS Collector or a loopback HTTP endpoint")

    if options.scope == "machine":
        sample = machine_sample
        source = Path("/proc")
    else:
        sample = container_sample
        source = Path("/sys/fs/cgroup")
        if Path("/proc/self/cgroup").read_text().strip() != "0::/" or not (source / "cpu.max").is_file():
            parser.error("Container sampling requires a private cgroup v2 namespace")

    start_busy, start_total, start_cores, _, _ = sample(source)
    time.sleep(options.interval)
    busy, total, cores, memory, limit = sample(source)
    utilization = None
    if cores == start_cores and cores > 0 and busy >= start_busy and total > start_total:
        utilization = (busy - start_busy) / ((total - start_total) * cores)
    resource = {
        "service.name": os.environ["OTEL_SERVICE_NAME"],
        "service.instance.id": os.environ.get("READOUT_INSTANCE_ID")
        or os.environ.get("FLY_MACHINE_ID")
        or socket.gethostname(),
    }
    if revision := os.environ.get("READOUT_SERVICE_VERSION"):
        resource["service.version"] = revision

    export(
        endpoint,
        resource,
        [
            ("readout.instance.cpu.utilization", "1", utilization),
            ("readout.instance.memory.usage", "By", memory),
            ("readout.instance.memory.limit", "By", limit),
        ],
    )


if __name__ == "__main__":
    main()
