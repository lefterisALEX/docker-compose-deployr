#!/bin/bash

# This script checks for new commits in the upstream repository and runs Docker Compose.
# Configuration can be overridden in ~/.deployr/.env.
# If INFISICAL_CLIENT_ID, INFISICAL_CLIENT_SECRET, and INFISICAL_PROJECT_ID are set, it pulls secrets from Infisical for the same path structure as your project.

if [ -f ~/.deployr/.env ]; then
  . ~/.deployr/.env
else
  echo "Error: .env file not found"
  exit 1
fi

INFISICAL_API_URL="${INFISICAL_API_URL:-https://app.infisical.com}"
DOCKER_COMPOSE_PATH="${DOCKER_COMPOSE_PATH:-.}"
ROOT_SECRETS_FILENAME="${ROOT_SECRETS_FILENAME:-.env}"
SUBDIR_SECRETS_FILENAME="${SUBDIR_SECRETS_FILENAME:-.env}"
BASE_DIR="/root/deployr/$DOCKER_COMPOSE_PATH"

cd "$BASE_DIR" || exit 1

fetch_infisical_secrets() {

  if [ -z "$INFISICAL_CLIENT_ID" ] || [ -z "$INFISICAL_CLIENT_SECRET" ] || [ -z "$INFISICAL_PROJECT_ID" ]; then
    echo "Skipping Infisical secret fetch: Missing INFISICAL_CLIENT_ID, INFISICAL_CLIENT_SECRET, or INFISICAL_PROJECT_ID"
    return
  fi

  echo "Logging in to Infisical..."
  INFISICAL_TOKEN=$(infisical login --method=universal-auth --client-id="$INFISICAL_CLIENT_ID" --client-secret="$INFISICAL_CLIENT_SECRET" --silent --plain --domain "$INFISICAL_API_URL" 2>&1)

  if echo "$INFISICAL_TOKEN" | grep -qi "error\|invalid"; then
    echo "Skipping Infisical secret fetch: Authentication failed - $INFISICAL_TOKEN"
    return
  fi

  export INFISICAL_TOKEN

  echo "Fetching root secrets..."
  infisical export --env=prod --projectId="$INFISICAL_PROJECT_ID" --domain "$INFISICAL_API_URL" > "$ROOT_SECRETS_FILENAME"

  for dir in */; do
    if [ -d "$dir" ]; then
      echo "Processing directory: $dir"
      infisical export --env=prod --path="/$dir" --projectId="$INFISICAL_PROJECT_ID" --domain "$INFISICAL_API_URL" > "$dir/$SUBDIR_SECRETS_FILENAME"

      if [ $? -eq 0 ]; then
        echo "Export successful for directory: $dir"
      else
        echo "Error: Export failed for directory: $dir"
      fi
    else
      echo "Skipping non-directory: $dir"
    fi
  done
}

update_and_apply_code() {
  git fetch

  if [ "$(git rev-list HEAD...origin/main --count)" -gt 0 ]; then
    echo "New commits found. Pulling changes..."
    git pull origin main
    docker compose -f "$BASE_DIR/docker-compose.yaml" up -d
  else
    echo "No new commits found."
  fi
}

fetch_infisical_secrets
update_and_apply_code

echo "Done"

