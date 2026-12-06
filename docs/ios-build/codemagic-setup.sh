#!/usr/bin/env bash
# TripSense iOS build helper for Codemagic.
#
#   ./codemagic-setup.sh vars      create/update the build variables in Codemagic (via its REST API)
#   ./codemagic-setup.sh build     start the iOS workflow, wait, and print why it failed (if it did)
#   ./codemagic-setup.sh all       vars, then build
#   ./codemagic-setup.sh bundle ID change the bundle id everywhere (Xcode project, Info.plist, codemagic.yaml)
#
# Needs: bash, curl, openssl or ssh-keygen, python3 (or python). Works on macOS, Linux, Git Bash.
# Reads ./.env (copy of env.example). Secrets are never printed and never written outside ./.secrets/.

set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SECRETS="$HERE/.secrets"
API="https://api.codemagic.io"

PY="$(command -v python3 || command -v python || true)"
[ -n "$PY" ] || { echo "python3 is required" >&2; exit 1; }

if [ -f "$HERE/.env" ]; then
  set -a; . "$HERE/.env"; set +a
fi

need() { [ -n "${!1:-}" ] || { echo "Missing $1 in $HERE/.env" >&2; exit 1; }; }
auth() { curl -sS -H "x-auth-token: $CODEMAGIC_API_TOKEN" "$@"; }

GROUP="${CODEMAGIC_GROUP:-tripsense_mobile}"
BRANCH="${CODEMAGIC_BRANCH:-main}"
WORKFLOW="${CODEMAGIC_WORKFLOW:-ios-release}"

resolve_app_id() {
  if [ -n "${CODEMAGIC_APP_ID:-}" ]; then return; fi
  need CODEMAGIC_REPO_URL
  CODEMAGIC_APP_ID="$(auth "$API/apps" | REPO="$CODEMAGIC_REPO_URL" "$PY" -c '
import sys, json, os
want = os.environ["REPO"].rstrip("/").removesuffix(".git").lower()
for a in json.load(sys.stdin).get("applications", []):
    if a.get("repository", {}).get("htmlUrl", "").rstrip("/").lower() == want:
        print(a["_id"]); break
')"
  [ -n "$CODEMAGIC_APP_ID" ] || { echo "No Codemagic app found for $CODEMAGIC_REPO_URL. Add the repo in Codemagic first (README step 3)." >&2; exit 1; }
  echo "Codemagic app: $CODEMAGIC_APP_ID"
}

# Create a secure variable in the group, or replace it when it already exists.
put_var() { # name, value
  local name="$1" value="$2"
  [ -n "$value" ] || { echo "  - $name: empty, skipped"; return; }
  local existing
  existing="$(auth "$API/apps/$CODEMAGIC_APP_ID/variables" | NAME="$name" GROUP="$GROUP" "$PY" -c '
import sys, json, os
for v in json.load(sys.stdin):
    if v.get("key") == os.environ["NAME"] and v.get("group") == os.environ["GROUP"]:
        print(v["id"]); break
')"
  local body
  body="$(NAME="$name" VAL="$value" GROUP="$GROUP" "$PY" -c '
import json, os
print(json.dumps({"key": os.environ["NAME"], "value": os.environ["VAL"], "group": os.environ["GROUP"], "secure": True}))
')"
  if [ -n "$existing" ]; then
    auth -X DELETE "$API/apps/$CODEMAGIC_APP_ID/variables/$existing" -o /dev/null
  fi
  auth -X POST -H "Content-Type: application/json" "$API/apps/$CODEMAGIC_APP_ID/variables" -d "$body" -o /dev/null -w "  - $name: HTTP %{http_code}\n"
}

cmd_vars() {
  need CODEMAGIC_API_TOKEN
  resolve_app_id
  mkdir -p "$SECRETS"; chmod 700 "$SECRETS"
  local key="$SECRETS/certificate_private_key.pem"
  if [ ! -f "$key" ]; then
    echo "Generating the code-signing private key in $key"
    ssh-keygen -t rsa -b 2048 -m PEM -f "$key" -q -N ""
    rm -f "$key.pub"
  fi
  echo "Writing variables to group '$GROUP':"
  put_var CERTIFICATE_PRIVATE_KEY "$(cat "$key")"
  put_var MAPVINA_API_KEY "${MAPVINA_API_KEY:-}"
  put_var TRIPSENSE_API_BASE_URL "${TRIPSENSE_API_BASE_URL:-}"
  put_var GOOGLE_SERVICE_INFO_PLIST "${GOOGLE_SERVICE_INFO_PLIST:-}"
  [ -n "${MAPVINA_API_KEY:-}" ] || echo "WARNING: MAPVINA_API_KEY is empty. The repo owner has to put the real key in .env and run 'vars' again."
}

cmd_build() {
  need CODEMAGIC_API_TOKEN
  resolve_app_id
  local id
  id="$(auth -X POST -H "Content-Type: application/json" "$API/builds" \
    -d "{\"appId\":\"$CODEMAGIC_APP_ID\",\"workflowId\":\"$WORKFLOW\",\"branch\":\"$BRANCH\"}" \
    | "$PY" -c 'import sys,json;print(json.load(sys.stdin)["buildId"])')"
  echo "Build started: https://codemagic.io/build/$id"
  local status="" json=""
  for _ in $(seq 1 120); do
    json="$(auth "$API/builds/$id")"
    status="$(echo "$json" | "$PY" -c 'import sys,json;print(json.load(sys.stdin)["build"]["status"])')"
    case "$status" in finished|failed|canceled|timeout|skipped) break;; esac
    sleep 15
  done
  echo "Status: $status"
  echo "$json" | "$PY" -c '
import sys, json
b = json.load(sys.stdin)["build"]
for a in b["buildActions"]:
    print(("  ok     " if a["status"] == "success" else "  " + a["status"].upper() + "  ") + a["name"])
print("Artifacts:", [x.get("name") for x in b.get("artefacts", [])])
'
  if [ "$status" != "finished" ]; then
    local failed
    failed="$(echo "$json" | "$PY" -c '
import sys, json
for a in json.load(sys.stdin)["build"]["buildActions"]:
    if a["status"] == "failed":
        print(a["_id"]); break
')"
    if [ -n "$failed" ]; then
      echo "---- log of the failed step (last 40 lines) ----"
      auth "$API/builds/$id/step/$failed" | grep -v 'available)' | tail -40 | cut -c1-240
    fi
    exit 1
  fi
}

cmd_bundle() {
  local new="${1:-}"
  [ -n "$new" ] || { echo "usage: $0 bundle com.example.app" >&2; exit 1; }
  local pbx="$ROOT/apps/mobile/tripsense/ios/Runner.xcodeproj/project.pbxproj"
  local plist="$ROOT/apps/mobile/tripsense/ios/Runner/Info.plist"
  local yaml="$ROOT/codemagic.yaml"
  local old
  old="$(grep -m1 'PRODUCT_BUNDLE_IDENTIFIER = ' "$pbx" | sed 's/.*= \(.*\);/\1/' | grep -v RunnerTests || true)"
  old="${old:-$(grep -m1 'BUNDLE_ID:' "$yaml" | awk '{print $2}')}"
  echo "Changing $old -> $new"
  sed -i.bak "s/$(printf '%s' "$old" | sed 's/\./\\./g')/$new/g" "$pbx" "$plist" "$yaml"
  rm -f "$pbx.bak" "$plist.bak" "$yaml.bak"
  grep -n "$new" "$yaml" "$plist" | head
}

case "${1:-}" in
  vars) cmd_vars ;;
  build) cmd_build ;;
  all) cmd_vars; cmd_build ;;
  bundle) shift; cmd_bundle "$@" ;;
  *) sed -n '2,10p' "$0"; exit 1 ;;
esac
