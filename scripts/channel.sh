#!/usr/bin/env bash
# Called from test-network/. Continue an interrupted join using the orderer's original block.
set -euo pipefail
export PATH="$PWD/../bin:$PATH"
export FABRIC_CFG_PATH="$PWD/../config"
block=channel-artifacts/mychannel.block
while IFS= read -r entry; do export "$entry"; done < <(bash ./setOrgEnv.sh Org1)
orderer=(-o localhost:7050 --ordererTLSHostnameOverride orderer.example.com --tls --cafile "$ORDERER_CA")
tls="$PWD/organizations/ordererOrganizations/example.com/orderers/orderer.example.com/tls"
for attempt in {1..30}; do
  if channels=$(osnadmin channel list --no-status -o localhost:7053 --ca-file "$ORDERER_CA" \
    --client-cert "$tls/server.crt" --client-key "$tls/server.key") &&
    jq -e 'has("channels") and (.channels == null or (.channels | type == "array"))' <<< "$channels" >/dev/null; then break; fi
  if [[ $attempt == 30 ]]; then echo "Cannot check orderer channel membership. Retry npm run network."; exit 1; fi
  sleep 2
done
if ! jq -e 'any(.channels[]?; .name == "mychannel")' <<< "$channels" >/dev/null; then
  exec ./network.sh createChannel -c mychannel
fi
mkdir -p channel-artifacts
for attempt in {1..30}; do
  if peer channel fetch 0 "$block.recovered" -c mychannel "${orderer[@]}"; then break; fi
  if [[ $attempt == 30 ]]; then echo "Existing mychannel is not serving blocks yet. Retry npm run network."; exit 1; fi
  sleep 2
done
mv "$block.recovered" "$block"
for org in 1 2; do
  while IFS= read -r entry; do export "$entry"; done < <(bash ./setOrgEnv.sh "Org$org")
  if ! peer channel getinfo -c mychannel >/dev/null 2>&1; then peer channel join -b "$block"; fi
  peer channel fetch config channel-artifacts/current.block -c mychannel "${orderer[@]}"
  if ! configtxlator proto_decode --type common.Block --input channel-artifacts/current.block |
    jq -e --arg org "$CORE_PEER_LOCALMSPID" '.data.data[0].payload.data.config.channel_group.groups.Application.groups[$org].values.AnchorPeers' >/dev/null; then
    bash scripts/setAnchorPeer.sh "$org" mychannel
  fi
done
