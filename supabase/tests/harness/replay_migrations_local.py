#!/usr/bin/env python3
"""Replay Supabase migrations in order against a throwaway local Postgres database.

usage: replay_migrations.py <migrations_dir> <dbname> <out_json> [--continue]
Each migration runs in its own transaction with ON_ERROR_STOP. Stops at the first
failure unless --continue is given (then later files run against a partial schema,
so subsequent failures may be cascades).
"""
import json
import os
import subprocess
import sys

mig_dir, db, out = sys.argv[1], sys.argv[2], sys.argv[3]
keep_going = "--continue" in sys.argv
base = ["psql", "-h", "/tmp", "-p", "54329", "-U", "postgres", "-X", "-q"]
env = dict(os.environ, PATH="/usr/lib/postgresql/16/bin:" + os.environ.get("PATH", ""))


def psql(dbname, *args):
    return subprocess.run(base + ["-d", dbname, *args], capture_output=True, text=True, env=env)


psql("postgres", "-c", f"DROP DATABASE IF EXISTS {db}")
psql("postgres", "-c", f"CREATE DATABASE {db}")
shim = psql(db, "-v", "ON_ERROR_STOP=1", "-f", "" + os.path.join(os.path.dirname(os.path.abspath(__file__)), "local_pg_supabase_shim.sql") + "")
if shim.returncode != 0:
    print("SHIM FAILED", shim.stderr[-500:])
    sys.exit(2)

results = []
for name in sorted(f for f in os.listdir(mig_dir) if f.endswith(".sql")):
    path = os.path.join(mig_dir, name)
    r = psql(db, "-v", "ON_ERROR_STOP=1", "--single-transaction",
             "-c", 'SET search_path = "$user", public, extensions', "-f", path)
    if r.returncode == 0:
        version = name.split("_", 1)[0]
        psql(db, "-c", f"INSERT INTO supabase_migrations.schema_migrations(version, name) "
                       f"VALUES ('{version}', '{name[:-4]}') ON CONFLICT DO NOTHING")
        results.append({"file": name, "status": "OK"})
    else:
        err = next((ln for ln in r.stderr.splitlines() if "ERROR" in ln), r.stderr.strip()[:300])
        results.append({"file": name, "status": "FAIL", "error": err[:400]})
        if not keep_going:
            break

ok = sum(1 for x in results if x["status"] == "OK")
fail = [x for x in results if x["status"] == "FAIL"]
json.dump({"applied": ok, "failed": len(fail), "attempted": len(results), "results": results}, open(out, "w"), indent=1)
print(f"applied={ok} failed={len(fail)} attempted={len(results)}")
for x in fail[:15]:
    print("FAIL", x["file"], "|", x["error"])
