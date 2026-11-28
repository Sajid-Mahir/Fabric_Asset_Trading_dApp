#!/usr/bin/env bash
# Keep enrollment files, containers, channel blocks and world state for the next lab.
set -euo pipefail
source "$(dirname "$0")/paths.sh"
[[ -z ${FABRIC_NETWORK_DIR:-} ]] || { echo "Pause your instructor-managed network separately."; exit 1; }
cd "$network_dir/compose"
export COMPOSE_PROJECT_NAME=bracassetlab
export DOCKER_SOCK=${DOCKER_SOCK:-/var/run/docker.sock}
working_dir=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' peer0.org1.example.com)
[[ "$working_dir" == "$PWD" ]] || { echo "This network is owned by another folder."; exit 1; }
docker compose -f compose-test-net.yaml -f docker/docker-compose-test-net.yaml -f compose-couch.yaml -f compose-ca.yaml stop

for node in peer0.org3.example.com ca_org3; do
  if [[ $(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$node" 2>/dev/null || true) == "$network_dir/addOrg3/compose" ]]; then
    docker stop "$node"
  fi
done

for cc in $(docker ps -q --filter network=bracassetlab_test --filter name='^/dev-peer'); do
  docker stop "$cc" >/dev/null 2>&1 || true
done
