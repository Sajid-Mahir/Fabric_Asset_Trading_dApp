#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "$0")/paths.sh"
[[ -x "$network_dir/network.sh" ]] || { echo "Start the network first (npm run network)."; exit 1; }
cd "$network_dir"
# Only deployment files enter the chaincode package, even after local unit tests.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
cp "$lab_dir"/chaincode/{index.js,trading.js,package.json,package-lock.json} "$stage/"
# The version follows the deployed code. Upstream deployCC selects the next sequence on upgrades.
version=$(cd "$stage" && sha256sum *.js *.json | sha256sum | cut -c1-12)
export FABRIC_CFG_PATH="$PWD/../config"
while IFS= read -r entry; do export "$entry"; done < <(bash ./setOrgEnv.sh Org1)
peer="$PWD/../bin/peer"
channel=${FABRIC_CHANNEL:-mychannel}
"$peer" channel getinfo -c "$channel" >/dev/null
committed=$("$peer" lifecycle chaincode querycommitted --channelID "$channel" --name bractrade --output json 2>/dev/null || true)
if [[ -n "$committed" ]] && jq -e --arg v "$version" '.version == $v' <<< "$committed" >/dev/null; then
  echo "This version of bractrade is already deployed on $channel."
  exit 0
fi
./network.sh deployCC -c "$channel" -ccn bractrade -ccp "$stage" -ccl javascript \
  -ccv "$version" -ccs auto -ccep "OR('Org1MSP.peer','Org2MSP.peer')"
