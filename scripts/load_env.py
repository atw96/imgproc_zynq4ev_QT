#!/usr/bin/env python3
import os, sys

def load(path):
    cfg = {}
    if not os.path.isfile(path):
        return cfg
    with open(path, "r", encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#") or ":" not in line:
                continue
            k, v = line.split(":", 1)
            cfg[k.strip()] = v.strip()
    return cfg

def repo_root():
    return os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))

def env():
    root = repo_root()
    cfg = load(os.path.join(root, "env.example.yaml"))
    cfg.update(load(os.path.join(root, "env.local.yaml")))
    return cfg

if __name__ == "__main__":
    e = env()
    key = sys.argv[1] if len(sys.argv) > 1 else ""
    print(e.get(key, ""))
