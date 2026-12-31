#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VENDOR="$ROOT/vendor/satisfecho-pos"
UPSTREAM="https://github.com/satisfecho/pos.git"

if ! command -v git >/dev/null 2>&1; then
  echo "Git is required. Install it first: sudo apt install git"
  exit 1
fi
if ! command -v docker >/dev/null 2>&1; then
  echo "Docker is required. Install Docker Engine and the Compose plugin first."
  exit 1
fi
if ! docker compose version >/dev/null 2>&1; then
  echo "Docker Compose plugin is required. See https://docs.docker.com/compose/install/linux/"
  exit 1
fi

mkdir -p "$ROOT/vendor"
if [ ! -d "$VENDOR/.git" ]; then
  git clone "$UPSTREAM" "$VENDOR"
else
  echo "Using existing checkout at $VENDOR"
fi

cd "$VENDOR"
if [ ! -f config.env ]; then
  cp config.env.example config.env
fi

echo
echo "Starting the upstream POS development stack..."
docker compose -f docker-compose.yml -f docker-compose.dev.yml --env-file config.env up -d

echo
echo "Services:"
docker compose -f docker-compose.yml -f docker-compose.dev.yml ps
echo
echo "Open the app at http://localhost:4202"
echo "Register your own local test restaurant at http://localhost:4202/register"
echo "API docs: http://localhost:4202/api/docs"
echo
echo "This runs the upstream Satisfecho POS unmodified as an isolated local baseline."
echo "Do not connect production X-Order/Supabase credentials to this test stack."
