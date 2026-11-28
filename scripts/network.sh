#!/usr/bin/env bash
# Start a lab-owned copy of the official test network, keeping previous lab volumes separate.
set -euo pipefail
source "$(dirname "$0")/paths.sh"
if [[ -n ${FABRIC_NETWORK_DIR:-} ]]; then
  echo "Using an instructor-managed network. Start its channel separately, then run npm run deploy."
  exit 1
fi
[[ -x "$samples/bin/peer" && -x "$samples/bin/fabric-ca-client" && -d "$samples/config" ]] || {
  echo "Set FABRIC_SAMPLES to the Fabric Samples checkout with bin/ and config/ from the intro lab."; exit 1;
}
export COMPOSE_PROJECT_NAME=bracassetlab
export CONTAINER_CLI_COMPOSE="docker compose"
export DOCKER_SOCK=${DOCKER_SOCK:-/var/run/docker.sock}
docker info >/dev/null
if [[ -n $(docker ps -aq --filter 'name=^/brac-paused-trading--') ]]; then
  echo "This trading network was parked. Follow the Lab 1 handoff in README.md to restore its container names."; exit 1
fi
for node in peer0.org1.example.com peer0.org2.example.com orderer.example.com ca_org1 ca_org2 ca_orderer couchdb0 couchdb1; do
  if docker container inspect "$node" >/dev/null 2>&1; then
    owner=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$node")
    owner_dir=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$node")
    if [[ "$owner" != "$COMPOSE_PROJECT_NAME" || "$owner_dir" != "$network_dir/compose" ]]; then
      echo "$node belongs to another network ($owner_dir). Follow the Lab 1 handoff in README.md."; exit 1
    fi
  fi
done
if [[ ! -f "$network_dir/network.sh" ]]; then
  if docker volume inspect bracassetlab_peer0.org1.example.com >/dev/null 2>&1; then
    echo "A prior trading ledger exists. Resume from the folder with its .runtime identities."; exit 1
  fi
  samples_revision=5789681b4f4d24e58fa40f19a69f5496892374b6
  if ! git -C "$samples" cat-file -e "$samples_revision:test-network/network.sh"; then
    echo "This checkout is missing the course samples revision. Fetch it as described in README.md."; exit 1
  fi
  mkdir -p "$runtime"
  git -C "$samples" archive "$samples_revision" test-network | tar -x -C "$runtime"
  ln -sfn "$samples/bin" "$runtime/bin"
  ln -sfn "$samples/config" "$runtime/config"
  # The sample publishes demo credentials. Bind its host ports to this PC.
  sed -Ei 's/^([[:space:]]*-[[:space:]]*)"?([0-9]+:[0-9]+)"?[[:space:]]*$/\1"127.0.0.1:\2"/' "$network_dir"/compose/*.yaml
  # Peer-built chaincode containers must join the same isolated Docker network.
  sed -i 's/fabric_test/bracassetlab_test/g' "$network_dir"/compose/*.yaml "$network_dir"/compose/docker/*.yaml
fi
cd "$network_dir"
# Catch an unavailable image before the upstream script begins waiting for CA certificates.
for image in hyperledger/fabric-ca:latest hyperledger/fabric-peer:latest hyperledger/fabric-orderer:latest hyperledger/fabric-nodeenv:2.5 couchdb:3.4.2; do
  docker image inspect "$image" >/dev/null 2>&1 || docker pull "$image"
done
compose=(docker compose -f compose/compose-test-net.yaml -f compose/docker/docker-compose-test-net.yaml
         -f compose/compose-couch.yaml -f compose/compose-ca.yaml)
# Some PCs bring peers up while CouchDB is still initializing its admin user.
"${compose[@]}" up -d --no-deps couchdb0 couchdb1
for port in 5984 7984; do
  for attempt in {1..60}; do
    if curl -fsS --max-time 2 -u admin:adminpw "http://127.0.0.1:$port/_session" 2>/dev/null | jq -e '.userCtx.name == "admin"' >/dev/null; then break; fi
    if [[ $attempt == 60 ]]; then echo "CouchDB on port $port is still starting. Retry npm run network."; exit 1; fi
    sleep 1
  done
done
if [[ -f "$runtime/channel-ready" ]]; then
  "${compose[@]}" start
else
  if [[ -d organizations/peerOrganizations ]]; then docker compose -f compose/compose-ca.yaml up -d; fi
  ./network.sh up -ca -s couchdb
  bash "$lab_dir/scripts/channel.sh"
  touch "$runtime/channel-ready"
fi

# On resume, Compose can return before either peer serves channel queries.
export FABRIC_CFG_PATH="$PWD/../config"
for org in Org1 Org2; do
  while IFS= read -r entry; do export "$entry"; done < <(bash ./setOrgEnv.sh "$org")
  for attempt in {1..30}; do
    if ../bin/peer channel getinfo -c mychannel >/dev/null 2>&1; then break; fi
    if [[ $attempt == 30 ]]; then echo "$org could not read mychannel. Check its peer logs."; exit 1; fi
    sleep 1
  done
done
echo "Both peers can read mychannel."
