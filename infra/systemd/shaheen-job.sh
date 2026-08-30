#!/bin/bash
# Fires one pipeline endpoint. Called by shaheen@.service; the instance name is
# the endpoint (ingest | build-issue | send-review | publish).
#
# Bodies match what /etc/cron.d/shaheen sent: build-issue and publish post an
# empty JSON object, the other two post nothing. Keep it that way unless the
# route signatures change.
set -euo pipefail

JOB="${1:?usage: shaheen-job.sh <ingest|build-issue|send-review|publish>}"
ENV_FILE="${SHAHEEN_ENV_FILE:-/root/shaheen/infra/.env}"
BASE_URL="${SHAHEEN_BASE_URL:-https://alshaheenai.com}"

case "$JOB" in
  ingest|build-issue|send-review|publish) ;;
  *) echo "unknown job: $JOB" >&2; exit 2 ;;
esac

if [[ ! -r "$ENV_FILE" ]]; then
  echo "cannot read $ENV_FILE" >&2
  exit 1
fi

INGEST_SECRET="$(grep -m1 '^INGEST_SECRET=' "$ENV_FILE" | cut -d= -f2-)"
if [[ -z "$INGEST_SECRET" ]]; then
  echo "INGEST_SECRET missing from $ENV_FILE" >&2
  exit 1
fi

args=(--fail --silent --show-error --max-time 900
      -X POST "$BASE_URL/api/cron/$JOB"
      -H "x-ingest-secret: $INGEST_SECRET")

case "$JOB" in
  build-issue|publish) args+=(-H 'content-type: application/json' -d '{}') ;;
esac

exec curl "${args[@]}"
