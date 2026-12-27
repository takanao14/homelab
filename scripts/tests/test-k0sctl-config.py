#!/usr/bin/env python3
"""Check the k0sctl configurations generated for every environment."""

import subprocess
import sys
from pathlib import Path

import yaml

K0S_DIR = Path(__file__).resolve().parents[2] / "k0s"
GENERATE = """
set -euo pipefail
set -a; source "$1/env/$2.sh"; set +a
export K0S_CLUSTER_NAME="$2-homelab" K0S_SSH_USER=ci K0S_SSH_KEY_PATH=/ci/key
source "$1/template_lib.sh"
generate_k0sctl_config /dev/stdout "$3"
"""


class UniqueKeyLoader(yaml.SafeLoader):
    """Reject duplicate keys, which YAML parsers otherwise merge silently."""

    def construct_mapping(self, node, deep=False):
        keys = [self.construct_object(key, deep=True) for key, _ in node.value]
        if len(keys) != len(set(keys)):
            raise yaml.YAMLError(f"duplicate key in {keys}{node.start_mark}")
        return super().construct_mapping(node, deep)


def environment(name):
    """Return the K0S_ variables an environment file sets."""
    output = subprocess.run(
        ["env", "-i", "bash", "-c", 'set -a; source "$1"; env', "-", str(K0S_DIR / f"env/{name}.sh")],
        check=True, capture_output=True, text=True,
    ).stdout
    return dict(line.split("=", 1) for line in output.splitlines() if line.startswith("K0S_"))


def addresses(env, variable):
    return [item for item in env.get(variable, "").split(",") if item]


def check(name, mode):
    env = environment(name)
    result = subprocess.run(
        ["bash", "-c", GENERATE, "-", str(K0S_DIR), name, mode],
        capture_output=True, text=True,
    )
    assert result.returncode == 0, result.stderr
    config = yaml.load(result.stdout, UniqueKeyLoader)
    spec = config["spec"]

    assert config["kind"] == "Cluster"
    assert config["metadata"]["name"] == f"{name}-homelab"
    assert spec["k0s"]["version"] == env["K0S_VERSION"]

    controllers = addresses(env, "K0S_CONTROLLER_ADDRESSES")
    gpu_workers = addresses(env, "K0S_GPU_WORKER_ADDRESSES")
    workers = addresses(env, "K0S_WORKER_ADDRESSES") + gpu_workers
    expected = [("controller", a) for a in controllers] + [("worker", a) for a in workers]
    assert [(h["role"], h["ssh"]["address"]) for h in spec["hosts"]] == expected

    for host in spec["hosts"]:
        if host["role"] != "worker":
            continue
        address = host["ssh"]["address"]
        labels = "--labels=homelab/l2-segment=" + "-".join(address.split(".")[:3])
        flags = [labels + ",gpu=amd", "--taints=gpu=amd:NoSchedule"] if address in gpu_workers else [labels]
        assert host["installFlags"] == flags, host["installFlags"]
        for file in host["files"]:
            assert Path(file["src"]).is_file(), file["src"]
        uploaded = [file["dstDir"] + Path(file["src"]).name for file in host["files"]]
        assert host["hooks"]["apply"]["before"] == uploaded

    cluster = spec["k0s"]["config"]["spec"]
    assert cluster["storage"]["type"] == ("etcd" if len(controllers) > 1 else "kine")
    assert cluster["network"]["provider"] == "custom"
    assert cluster["network"]["kubeProxy"]["disabled"] is True

    coredns = yaml.dump(cluster)
    assert ("coredns" in coredns) == bool(gpu_workers)

    # Waiting before Helmfile installs Cilium would deadlock a bootstrap.
    assert spec["options"]["wait"]["enabled"] is (mode == "upgrade")
    assert ("drain" in spec["options"]) == (mode == "upgrade")


def main():
    failed = False
    for env_file in sorted((K0S_DIR / "env").glob("*.sh")):
        for mode in ("bootstrap", "upgrade"):
            label = f"{env_file.stem} {mode}"
            try:
                check(env_file.stem, mode)
                print(f"OK: {label}")
            except (AssertionError, KeyError, TypeError, yaml.YAMLError) as error:
                print(f"FAILED: {label}: {type(error).__name__}: {error}", file=sys.stderr)
                failed = True
    return failed


if __name__ == "__main__":
    sys.exit(main())
