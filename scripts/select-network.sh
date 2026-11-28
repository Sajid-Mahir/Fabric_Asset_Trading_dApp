#!/usr/bin/env bash
# Free the standard Fabric names and ports while preserving both lab installations.
set -euo pipefail
source "$(dirname "$0")/paths.sh"
case ${1:-} in
  intro) target=intro; other=trading ;;
  trading) target=trading; other=intro ;;
  *) echo "Usage: bash scripts/select-network.sh intro|trading [--apply]"; exit 2 ;;
esac
[[ $# == 1 || ( $# == 2 && $2 == --apply ) ]] || { echo "Unexpected switch option."; exit 2; }
intro=$(realpath -m "$samples/test-network")
trading=$(realpath -m "$runtime/test-network")
[[ "$intro" != "$trading" ]] || { echo "The two networks must have separate folders."; exit 1; }
docker info >/dev/null
names=(peer0.org1.example.com peer0.org2.example.com peer0.org3.example.com orderer.example.com
       couchdb0 couchdb1 couchdb4 ca_org1 ca_org2 ca_org3 ca_orderer)
# Inspect each exact name before making changes. Docker IDs keep the operation scoped.
declare -a park_ids=() park_names=() restore_ids=() restore_names=()
for name in "${names[@]}"; do
  path=compose
  case "$name" in peer0.org3.example.com|ca_org3|couchdb4) path=addOrg3/compose ;; esac
  for slot in "$name" "brac-paused-${target}--$name" "brac-paused-${other}--$name"; do
    id=$(docker ps -aq --no-trunc --filter "name=^/${slot//./\\.}$")
    [[ -n "$id" ]] || continue
    owner=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$id")
    service=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.service"}}' "$id")
    if [[ "$service" == "$name" && "$owner" == "$intro/$path" ]]; then lab=intro
    elif [[ "$service" == "$name" && "$owner" == "$trading/$path" ]]; then lab=trading
    else echo "Unrecognized owner for $slot ($owner). No changes made."; exit 1
    fi
    if [[ "$slot" == "$name" ]]; then
      if docker container inspect "brac-paused-${lab}--$name" >/dev/null 2>&1; then
        echo "Two $lab containers claim $name. Check them with the instructor."; exit 1
      fi
      if [[ "$lab" == "$other" ]]; then
        park_ids+=("$id"); park_names+=("brac-paused-${other}--$name")
        echo "Park $lab container $name"
      fi
    elif [[ "$slot" != "brac-paused-${lab}--$name" ]]; then
      echo "$slot belongs to the wrong folder. No changes made."; exit 1
    elif [[ "$lab" == "$target" ]]; then
      restore_ids+=("$id"); restore_names+=("$name")
      echo "Restore $lab container name $name"
    fi
  done
done
if [[ ${2:-} != --apply ]]; then echo "Preview complete. No changes made."; exit 0; fi
for i in "${!park_ids[@]}"; do
  docker stop "${park_ids[i]}" >/dev/null
  docker rename "${park_ids[i]}" "${park_names[i]}"
done
for i in "${!restore_ids[@]}"; do docker rename "${restore_ids[i]}" "${restore_names[i]}"; done
echo "Standard container names are available for $target. Start that lab separately."
