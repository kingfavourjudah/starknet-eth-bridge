#!/bin/bash
# Deploy L1 (Ethereum) contracts to anvil devnet

set -e

# Default values
RPC_URL="${RPC_URL:-http://127.0.0.1:8545}"
PRIVATE_KEY="${PRIVATE_KEY:-0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80}"

# Mock Starknet Core address (in real deployment, use actual Starknet Core Contract)
STARKNET_CORE="${STARKNET_CORE:-0x5FbDB2315678afecb367f032d93F642f64180aa3}"

echo "Deploying to Ethereum devnet at $RPC_URL"

cd solidity

# Deploy Mock Starknet Core (for testing)
echo "Deploying MockStarknetMessaging..."
STARKNET_CORE=$(forge create test/HavilahTokenBridge.t.sol:MockStarknetMessaging \
    --rpc-url $RPC_URL \
    --private-key $PRIVATE_KEY \
    --json | jq -r '.deployedTo')
echo "MockStarknetMessaging deployed at: $STARKNET_CORE"

# Get governor address from private key
GOVERNOR=$(cast wallet address --private-key $PRIVATE_KEY)
echo "Governor address: $GOVERNOR"

# Deploy HavilahTokenBridge
echo "Deploying HavilahTokenBridge..."
BRIDGE_ADDRESS=$(forge create src/HavilahTokenBridge.sol:HavilahTokenBridge \
    --constructor-args $STARKNET_CORE $GOVERNOR \
    --rpc-url $RPC_URL \
    --private-key $PRIVATE_KEY \
    --json | jq -r '.deployedTo')
echo "HavilahTokenBridge deployed at: $BRIDGE_ADDRESS"

# Deploy MintableTokenMock
echo "Deploying MintableTokenMock..."
TOKEN_ADDRESS=$(forge create src/MintableTokenMock.sol:MintableTokenMock \
    --constructor-args $BRIDGE_ADDRESS \
    --rpc-url $RPC_URL \
    --private-key $PRIVATE_KEY \
    --json | jq -r '.deployedTo')
echo "MintableTokenMock deployed at: $TOKEN_ADDRESS"

# Configure bridge
echo "Setting token on bridge..."
cast send $BRIDGE_ADDRESS "setToken(address)" $TOKEN_ADDRESS \
    --rpc-url $RPC_URL \
    --private-key $PRIVATE_KEY

# Read L2 deployment info if available
if [ -f "../.l2_deployment" ]; then
    source ../.l2_deployment
    echo "Found L2 deployment, configuring L1 bridge..."

    # Set L2 bridge address
    cast send $BRIDGE_ADDRESS "setL2Bridge(uint256)" $BRIDGE_ADDRESS \
        --rpc-url $RPC_URL \
        --private-key $PRIVATE_KEY

    # Set L2 handler selector (sn_keccak("handle_deposit") truncated)
    # Pre-computed: 0x02d757788a8d8d6f21d1cd40bce38a8222d70654214e96ff95d8086e684fbee5
    L2_HANDLER_SELECTOR="0x02d757788a8d8d6f21d1cd40bce38a8222d70654214e96ff95d8086e684fbee5"
    cast send $BRIDGE_ADDRESS "setL2HandlerSelector(uint256)" $L2_HANDLER_SELECTOR \
        --rpc-url $RPC_URL \
        --private-key $PRIVATE_KEY
fi

echo ""
echo "=========================================="
echo "L1 Deployment Complete"
echo "=========================================="
echo "Starknet Core (Mock): $STARKNET_CORE"
echo "Bridge Address: $BRIDGE_ADDRESS"
echo "Token Address: $TOKEN_ADDRESS"
echo "Governor: $GOVERNOR"
echo "=========================================="

cd ..

# Export for reference
echo "STARKNET_CORE=$STARKNET_CORE" > .l1_deployment
echo "BRIDGE_ADDRESS=$BRIDGE_ADDRESS" >> .l1_deployment
echo "TOKEN_ADDRESS=$TOKEN_ADDRESS" >> .l1_deployment
echo "GOVERNOR=$GOVERNOR" >> .l1_deployment
