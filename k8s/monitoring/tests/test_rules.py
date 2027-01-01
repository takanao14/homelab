#!/usr/bin/env python3
"""Usage: python3 test_rules.py <rendered-prd-dir> (requires PyYAML and promtool)."""
import pathlib
import subprocess
import sys
import tempfile
import yaml


def check(chart, resource_name, fixture):
    rendered = yaml.safe_load_all((pathlib.Path(sys.argv[1]) / f"{chart}.yaml").read_text())
    resource = next(item for item in rendered if item and item.get("kind") == "PrometheusRule" and item["metadata"]["name"] == resource_name)
    with tempfile.TemporaryDirectory(prefix="prom-rules-") as directory:
        rules = pathlib.Path(directory) / "rules.yaml"
        rules.write_text(yaml.safe_dump(resource["spec"]))
        tests = yaml.safe_load(pathlib.Path(__file__).with_name(fixture).read_text())
        tests["rule_files"] = [str(rules)]
        test_file = pathlib.Path(directory) / "tests.yaml"
        test_file.write_text(yaml.safe_dump(tests))
        subprocess.run(["promtool", "test", "rules", str(test_file)], check=True)


check("node-exporter-external", "led-service-external", "test_led_service_rules.yaml")
check("dnsdist", "dnsdist-external", "test_dnsdist_rules.yaml")
