#!/usr/bin/env bash
set -euo pipefail

BASE_URL="${1:-http://localhost:4202}"
BASE_URL="${BASE_URL%/}"

if ! command -v curl >/dev/null 2>&1; then
  echo "curl is required. Install it with: sudo apt install curl"
  exit 1
fi

check() {
  local label="$1"
  local url="$2"
  local expected="$3"
  local code
  code="$(curl --silent --show-error --output /tmp/x-order-check-response --write-out '%{http_code}' --max-time 10 "$url" || true)"
  if [[ "$code" =~ $expected ]]; then
    printf 'PASS  %-22s HTTP %s  %s\n' "$label" "$code" "$url"
  else
    printf 'FAIL  %-22s HTTP %s  %s\n' "$label" "${code:-no response}" "$url"
    if [[ -s /tmp/x-order-check-response ]]; then
      head -c 500 /tmp/x-order-check-response
      printf '\n'
    fi
    return 1
  fi
}

echo "Checking X-Order local foundation at $BASE_URL"
check "app" "$BASE_URL/" '^(200|301|302)$'
check "registration page" "$BASE_URL/register" '^(200|301|302)$'
check "API documentation" "$BASE_URL/api/docs" '^(200|301|302)$'
check "API health" "$BASE_URL/api/health" '^200$'
check "database health" "$BASE_URL/api/health/db" '^200$'

echo
echo "HTTP smoke checks passed. These checks do NOT prove login, QR ordering,"
echo "kitchen updates, tenant isolation, or payment workflows; those need manual"
echo "end-to-end testing with a local test restaurant."
