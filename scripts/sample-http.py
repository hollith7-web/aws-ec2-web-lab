"""Measure a small HTTP baseline on a web server you operate."""

import argparse
from concurrent.futures import ThreadPoolExecutor
import csv
from datetime import datetime, timezone
from http.client import HTTPConnection, HTTPException
from pathlib import Path
from time import perf_counter, sleep


def observe(host, phase, sequence):
    started = datetime.now(timezone.utc).isoformat(timespec="milliseconds")
    connection = HTTPConnection(host, timeout=3)
    begin = perf_counter()
    status, body_ok, error = "", False, ""
    try:
        connection.request("GET", "/health", headers={"User-Agent": "EC2-Web-Lab-Metrics/1"})
        response = connection.getresponse()
        status = response.status
        body_ok = response.read().strip() == b"OK"
    except (OSError, HTTPException) as exc:
        error = type(exc).__name__
    finally:
        connection.close()
    return phase, sequence, started, status, round((perf_counter() - begin) * 1000, 3), body_ok, error


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("host", help="Public IPv4 or hostname for your instance")
    parser.add_argument("phase", choices=("baseline", "sample", "recovery"))
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    rate = 5 if args.phase == "sample" else 1
    duration = 20
    with ThreadPoolExecutor(max_workers=rate) as pool:
        observations = []
        start = perf_counter()
        for sequence in range(1, rate * duration + 1):
            sleep(max(0, start + (sequence - 1) / rate - perf_counter()))
            observations.append(pool.submit(observe, args.host, args.phase, sequence))
        sleep(max(0, start + duration - perf_counter()))

    with args.output.open("w", encoding="utf-8", newline="") as file:
        writer = csv.writer(file)
        writer.writerow(("phase", "sequence", "started_utc", "http_status", "total_ms", "body_ok", "error"))
        writer.writerows(observation.result() for observation in observations)


if __name__ == "__main__":
    main()
