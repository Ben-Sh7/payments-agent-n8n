#!/bin/sh
# Saves the workflows from the n8n editor to workflows/. Run it from the project folder:
#   docker compose exec n8n sh /scripts/export-workflows.sh
# n8n's own export also contains the account owner's name and email; only the listed fields are kept.
set -eu
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT
n8n export:workflow --all --separate --output="$dir/"
FROM="$dir" TO="${WORKFLOWS_DIR:-/workflows}" node -e '
  const fs = require("fs"), path = require("path");
  const { FROM, TO } = process.env;
  for (const file of fs.readdirSync(FROM)) {
    const w = JSON.parse(fs.readFileSync(path.join(FROM, file), "utf8"));
    if (w.isArchived) continue;
    const { id, name, nodes, connections, settings } = w;
    const kept = { id, name, active: false, nodes, connections, settings, pinData: {} };
    fs.writeFileSync(path.join(TO, file), JSON.stringify(kept, null, 2) + "\n");
    console.log("saved " + file);
  }
'
