#!/usr/bin/env python3
"""Emit a deployment marker through a trusted OpenTelemetry Collector."""

import argparse
import json
import time
import urllib.request


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--endpoint", required=True, help="OTLP/HTTP base URL")
    parser.add_argument("--service", required=True)
    parser.add_argument("--environment", required=True)
    parser.add_argument("--revision", required=True)
    parser.add_argument("--kind", choices=("canary", "rollout", "rollback"), default="rollout")
    parser.add_argument("--ci-url")
    args = parser.parse_args()

    def attr(key, value):
        return {"key": key, "value": {"stringValue": value}}

    event_attrs = [attr("readout.rollout.kind", args.kind)]
    if args.ci_url:
        event_attrs.append(attr("readout.rollout.url", args.ci_url))
    data = {
        "resourceLogs": [
            {
                "resource": {
                    "attributes": [
                        attr("service.name", args.service),
                        attr("service.version", args.revision),
                        attr("deployment.environment.name", args.environment),
                    ]
                },
                "scopeLogs": [
                    {
                        "scope": {"name": "readout.deployments"},
                        "logRecords": [
                            {
                                "eventName": "deployment.completed",
                                "timeUnixNano": str(time.time_ns()),
                                "body": {"stringValue": f"{args.kind.capitalize()} completed"},
                                "attributes": event_attrs,
                            }
                        ],
                    }
                ],
            }
        ]
    }
    request = urllib.request.Request(
        args.endpoint.rstrip("/") + "/v1/logs",
        data=json.dumps(data).encode(),
        headers={"Content-Type": "application/json"},
    )
    with urllib.request.urlopen(request, timeout=10) as response:
        payload = json.load(response)
    if int(payload.get("partialSuccess", {}).get("rejectedLogRecords", 0)):
        raise SystemExit("Deployment event was rejected by the Collector")


if __name__ == "__main__":
    main()
