#!/usr/bin/env bash
# Read the current channel configuration using the Org1 administrator's identity.
set -euo pipefail
source "$(dirname "$0")/paths.sh"
cd "$network_dir"
export PATH="$PWD/../bin:$PATH" FABRIC_CFG_PATH="$PWD/../config"
while IFS= read -r entry; do export "$entry"; done < <(bash ./setOrgEnv.sh Org1)
block=$(mktemp)
trap 'rm -f "$block"' EXIT
channel=${FABRIC_CHANNEL:-mychannel}
peer channel fetch config "$block" -c "$channel" -o localhost:7050 \
  --ordererTLSHostnameOverride orderer.example.com --tls --cafile "$ORDERER_CA"
configtxlator proto_decode --type common.Block --input "$block" |
  jq -r '.data.data[0].payload.data.config.channel_group.groups.Application.groups | keys[]'
