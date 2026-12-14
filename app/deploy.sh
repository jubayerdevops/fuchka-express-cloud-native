#!/usr/bin/env bash
# Runs ON THE SHOP SERVER inside the deploy folder (next to docker-compose.yml).
#   bash deploy.sh deploy <tag>     pull and start version <tag>
#   bash deploy.sh mark-good <tag>  remember <tag> as the last healthy version
#   bash deploy.sh rollback         go back to the last healthy version
# secrets.env (DB_PASSWORD=...) is written by Jenkins, chmod 600, never in Git.
set -euo pipefail
cd "$(dirname "$0")"

APP_URL="${APP_URL:-http://localhost:8088}"

write_env() {
  umask 077
  { echo "TAG=$1"; cat secrets.env; } > .env
}

wait_healthy() {
  for i in $(seq 1 20); do
    if curl -fsS "$APP_URL/api/health/" >/dev/null 2>&1; then
      echo "Healthy after $i check(s)"
      return 0
    fi
    sleep 3
  done
  echo "Still unhealthy after 60s"
  return 1
}

case "${1:-}" in
  deploy)
    TAG="${2:?usage: deploy.sh deploy <tag>}"
    echo "==> Deploying version $TAG"
    write_env "$TAG"
    docker compose pull
    docker compose up -d --remove-orphans
    docker compose ps
    ;;
  mark-good)
    echo "${2:?usage: deploy.sh mark-good <tag>}" > last_good_tag
    echo "==> Version $2 marked as last good"
    ;;
  rollback)
    if [ ! -s last_good_tag ]; then
      echo "No last good version recorded, nothing to roll back to" >&2
      exit 1
    fi
    GOOD="$(cat last_good_tag)"
    echo "==> ROLLBACK to last good version $GOOD"
    write_env "$GOOD"
    docker compose up -d --remove-orphans
    wait_healthy
    echo "==> Rollback complete, running $GOOD"
    ;;
  *)
    echo "usage: deploy.sh deploy <tag> | mark-good <tag> | rollback" >&2
    exit 2
    ;;
esac
