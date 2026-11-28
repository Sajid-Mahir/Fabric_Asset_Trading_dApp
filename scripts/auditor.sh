#!/usr/bin/env bash
# Explicit instructor opt-in: adds Org3MSP to this course network's channel configuration.
set -euo pipefail
source "$(dirname "$0")/paths.sh"
[[ -z ${FABRIC_NETWORK_DIR:-} ]] || { echo "Use the project-managed network for this extension."; exit 1; }
cd "$network_dir"
export COMPOSE_PROJECT_NAME=bracassetlab CONTAINER_CLI_COMPOSE="docker compose"
export PATH="$PWD/../bin:$PATH" FABRIC_CFG_PATH="$PWD/../config"
for node in peer0.org1.example.com peer0.org2.example.com; do
  actual=$(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$node")
  [[ "$actual" == "$PWD/compose" ]] || { echo "Different trading network on this machine."; exit 1; }
done
while IFS= read -r entry; do export "$entry"; done < <(bash setOrgEnv.sh Org1)
definition=$(peer lifecycle chaincode querycommitted -C mychannel -n bractrade --output json)
package=$(peer lifecycle chaincode calculatepackageid bractrade.tar.gz)
approved=$(peer lifecycle chaincode queryapproved -C mychannel -n bractrade --output json)
[[ $(jq -r '[.. | objects | .package_id? // empty][0]' <<< "$approved") == "$package" ]] || { echo "Expected the package deployed on Org1."; exit 1; }
for node in ca_org3 peer0.org3.example.com; do
  if docker inspect "$node" >/dev/null 2>&1; then
    [[ $(docker inspect -f '{{index .Config.Labels "com.docker.compose.project.working_dir"}}' "$node") == "$PWD/addOrg3/compose" ]] || { echo "Another Org3 uses these ports."; exit 1; }
    docker start "$node" >/dev/null
  fi
done
# Patch only the staged upstream compose files, just as the two-org setup does.
sed -Ei 's/fabric_test/bracassetlab_test/g; s/^([[:space:]]*-[[:space:]]*)"?([0-9]+:[0-9]+)"?[[:space:]]*$/\1"127.0.0.1:\2"/' addOrg3/compose/*.yaml addOrg3/compose/docker/*.yaml
orgdir="$PWD/organizations/peerOrganizations/org3.example.com"
org3env() {
  export CORE_PEER_LOCALMSPID=Org3MSP CORE_PEER_ADDRESS=localhost:11051
  export CORE_PEER_TLS_ROOTCERT_FILE="$orgdir/peers/peer0.org3.example.com/tls/ca.crt"
  export CORE_PEER_MSPCONFIGPATH="$orgdir/users/Admin@org3.example.com/msp"
}
config=$(mktemp)
trap 'rm -f "$config"' EXIT
# A restarted peer can answer queries before the orderer has elected its leader.
for attempt in {1..30}; do
  if peer channel fetch config "$config" -c mychannel -o localhost:7050 --ordererTLSHostnameOverride orderer.example.com --tls --cafile "$ORDERER_CA"; then break; fi
  if [[ $attempt == 30 ]]; then echo "Orderer could not serve mychannel. Check docker logs orderer.example.com."; exit 1; fi
  sleep 2
done
if ! configtxlator proto_decode --input "$config" --type common.Block | jq -e '.data.data[0].payload.data.config.channel_group.groups.Application.groups.Org3MSP' >/dev/null; then
  (cd addOrg3 && ./addOrg3.sh up -ca -c mychannel)
fi
org3env
if ! peer channel getinfo -c mychannel >/dev/null 2>&1; then
  peer channel fetch 0 "$config" -c mychannel -o localhost:7050 --ordererTLSHostnameOverride orderer.example.com --tls --cafile "$ORDERER_CA"
  peer channel join -b "$config"
fi
if ! peer lifecycle chaincode queryinstalled --output json | jq -e --arg p "$package" 'any(.installed_chaincodes[]?; .package_id == $p)' >/dev/null; then
  peer lifecycle chaincode install bractrade.tar.gz
fi
version=$(jq -r '.version' <<< "$definition")
sequence=$(jq -r '.sequence' <<< "$definition")
if ! peer lifecycle chaincode queryapproved -C mychannel -n bractrade --output json 2>/dev/null | jq -e --arg p "$package" --arg s "$sequence" '([.. | objects | .package_id? // empty] | index($p) != null) and (.sequence|tostring) == $s' >/dev/null; then
  peer lifecycle chaincode approveformyorg -o localhost:7050 --ordererTLSHostnameOverride orderer.example.com --tls --cafile "$ORDERER_CA" -C mychannel -n bractrade --version "$version" --sequence "$sequence" --package-id "$package" --signature-policy "OR('Org1MSP.peer','Org2MSP.peer')"
fi
peer chaincode query -C mychannel -n bractrade -c '{"Args":["ListAssets"]}'
