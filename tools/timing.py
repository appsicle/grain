"""Summarize only delivered frames. Accept one or more complete actions.sh logs."""
import csv
import sys
from collections import defaultdict
from math import ceil
from statistics import median


def percentile(values, p):
    data = sorted(values)
    return data[ceil(len(data) * p / 100) - 1]


def read(path):
    starts, work, screen = {}, {}, {}
    with open(path) as log:
        for line in log:
            parts = line.split()
            if not parts:
                continue
            kind = parts[0]
            if kind == "ACTION" and parts[2] != "startup":
                starts[parts[1]] = (parts[2], *map(float, parts[3:5]))
            elif kind == "PRESENT":
                screen[parts[1]] = float(parts[2])
            elif kind == "FRAME":
                work[parts[1]] = float(parts[3])
            elif kind == "FAILED":
                raise ValueError(line)
    if not starts or not starts.keys() <= (work.keys() & screen.keys()):
        raise ValueError(f"Missing displayed frames in {path}")
    for frame, (label, handler, cpu) in starts.items():
        if label.startswith("search"):
            label = "search"
        yield label, [handler, cpu, work[frame], screen[frame]]


def report(paths):
    group = defaultdict(list)
    for path in paths:
        for label, metrics in read(path):
            group[label].append(metrics)
            group["all"].append(metrics)
    out = csv.writer(sys.stdout)
    out.writerow(["action", "samples"] + [f"{metric}_{p}_ms" for metric in
                  ("handler", "cpu", "gpu", "screen") for p in ("median", "p95", "max")])
    for label in sorted(group):
        values = group[label]
        out.writerow([label, len(values)] + [f"{stat:.4f}" for times in zip(*values)
                     for stat in (median(times), percentile(times, 95), max(times))])


if __name__ == "__main__":
    report(sys.argv[1:])
