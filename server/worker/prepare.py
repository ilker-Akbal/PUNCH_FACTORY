"""Generate a disposable Workers config. No credentials or remote mutation here."""
from pathlib import Path
import argparse
import json
import uuid

HERE = Path(__file__).resolve().parent

def configure(path, scope, identifier=None):
    if scope not in ("Sandbox", "Production"):
        raise ValueError("Unknown environment")
    label = 'punch-factory-' + scope.lower()
    db = {"binding":"DB", "database_name":label + "-v1"}
    if identifier:
        db["database_id"] = str(uuid.UUID(identifier))
    config = dict(name=label, main=(HERE/"index.mjs").as_posix(), compatibility_date="2026-06-01",
                  compatibility_flags=["nodejs_compat"], workers_dev=True, preview_urls=False,
                  vars={"SCOPE":scope},
                  observability={"enabled":False}, send_metrics=False,
                  triggers={"crons":["21 2 * * *"]}, d1_databases=[db])
    path.write_text(json.dumps(config,indent=2)+"\n",encoding="utf8")
    return label

if __name__ == '__main__':
    p = argparse.ArgumentParser()
    p.add_argument('out', type=Path)
    p.add_argument('scope', choices=['Sandbox','Production'])
    p.add_argument('--database-id')
    args = p.parse_args()
    configure(args.out,args.scope,args.database_id)
