#!/bin/sh
# Runs inside the n8n container: loads the credentials and workflows, publishes them, starts n8n.
# The files in workflows/ are the source of truth and replace the copies inside n8n on every
# start. Changed something in the editor? Export it first: scripts/export-workflows.sh.
set -eu
umask 077
: "${ANTHROPIC_API_KEY:?Set ANTHROPIC_API_KEY in the .env file}"

creds="$(mktemp)"
trap 'rm -f "$creds"' EXIT
node -e '
  const e = process.env;
  console.log(JSON.stringify([
    { id: "anthropicKey001", name: "Anthropic", type: "anthropicApi",
      data: { apiKey: e.ANTHROPIC_API_KEY, url: e.ANTHROPIC_BASE_URL || "https://api.anthropic.com" } },
    { id: "paymentsDb00001", name: "Payments DB", type: "postgres",
      data: { host: e.DB_HOST, port: Number(e.DB_PORT || 5432), database: "payments", user: "bot_app",
              password: e.BOT_DB_PASSWORD, ssl: "disable" } },
  ]));
' > "$creds"
n8n import:credentials --input="$creds"
rm -f "$creds"

n8n import:workflow --separate --input="${WORKFLOWS_DIR:-/workflows}"
for id in 1-support-agent 2-chat-page 3-model-check 4-model-check-report; do
  n8n publish:workflow --id="$id"
done

# The key now lives encrypted in n8n; the running server does not need it in its environment.
unset ANTHROPIC_API_KEY BOT_DB_PASSWORD
exec n8n start
