# Shared by the two instructor setup commands.
lab_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
samples=${FABRIC_SAMPLES:-"$HOME/fabric-lab/fabric-samples"}
runtime=${TRADING_RUNTIME:-"$lab_dir/.runtime"}
network_dir=${FABRIC_NETWORK_DIR:-"$runtime/test-network"}
