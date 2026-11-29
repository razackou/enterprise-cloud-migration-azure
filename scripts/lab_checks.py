"""Offline checks for address overlap and complete synthetic data comparison."""
import argparse
import hashlib
import ipaddress
import json
from pathlib import Path


def check_networks(networks):
    parsed = [(name, ipaddress.IPv4Network(cidr, strict=True)) for name, cidr in networks]
    for index, (name, network) in enumerate(parsed):
        for other_name, other in parsed[index + 1:]:
            if network.overlaps(other):
                raise ValueError(f"Address overlap: {name} {network} and {other_name} {other}")
    return {name: str(network) for name, network in parsed}


def canonical_snapshot(snapshot):
    expected = {"schema_version", "customers", "orders", "invoices"}
    if set(snapshot) != expected or snapshot["schema_version"] != 1:
        raise ValueError("Unknown or incomplete snapshot schema")
    normalized = {"schema_version": 1}
    for table, key in (("customers", "CustomerId"), ("orders", "OrderId"), ("invoices", "InvoiceId")):
        rows = snapshot[table]
        if not isinstance(rows, list) or (table != "invoices" and not rows):
            raise ValueError(f"Missing dataset: {table}")
        if any(not isinstance(row, dict) or key not in row for row in rows):
            raise ValueError(f"Invalid row in {table}")
        ids = [row[key] for row in rows]
        if any(type(value) is not int for value in ids) or len(set(ids)) != len(ids):
            raise ValueError(f"Invalid or duplicate primary key in {table}")
        normalized[table] = sorted(rows, key=lambda row: row[key])
    return json.dumps(normalized, sort_keys=True, ensure_ascii=False, separators=(",", ":"))


def compare_snapshots(source, target):
    before, after = canonical_snapshot(source), canonical_snapshot(target)
    if before != after:
        raise ValueError("Source and target row data differ; do not enable target writers")
    return {"result": "match", "sha256": hashlib.sha256(before.encode()).hexdigest(),
            "rows": {name: len(source[name]) for name in ("customers", "orders", "invoices")}}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    network = sub.add_parser("networks")
    network.add_argument("--hub", default="10.60.0.0/16")
    network.add_argument("--spoke", default="10.61.0.0/16")
    network.add_argument("--vpn", default="172.29.240.0/24")
    network.add_argument("--local", required=True, nargs="+", help="All host, VMware and LAN CIDRs")
    compare = sub.add_parser("compare")
    compare.add_argument("source", type=Path)
    compare.add_argument("target", type=Path)
    args = parser.parse_args()
    try:
        if args.command == "networks":
            result = check_networks([("hub", args.hub), ("spoke", args.spoke), ("vpn", args.vpn)] +
                                    [(f"local-{i}", value) for i, value in enumerate(args.local)])
        else:
            result = compare_snapshots(json.loads(args.source.read_text(encoding="utf-8-sig")),
                                       json.loads(args.target.read_text(encoding="utf-8-sig")))
        print(json.dumps(result, indent=2))
    except (ValueError, OSError) as error:
        parser.exit(1, f"Validation failed: {error}\n")


if __name__ == "__main__":
    main()
