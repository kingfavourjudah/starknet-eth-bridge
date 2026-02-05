#!/bin/bash
# Deploy L2 (Starknet) contracts to devnet

set -e

# Default values
DEVNET_URL="${DEVNET_URL:-http://127.0.0.1:5050}"
ACCOUNT_ADDRESS="${ACCOUNT_ADDRESS:-0x64b48806902a367c8598f4f95c305e8c1a1acba5f082d294a43793113115691}"
PRIVATE_KEY="${PRIVATE_KEY:-0x71d7bb07b9a64f6f78ac4c816aff4da9}"

echo "Deploying to Starknet devnet at $DEVNET_URL"

# Build contracts
echo "Building contracts..."
scarb build

# Declare HavilahTokenBridge
echo "Declaring HavilahTokenBridge..."
BRIDGE_CLASS_HASH=$(starkli declare target/dev/havilah_token_bridge_HavilahTokenBridge.contract_class.json \
    --rpc $DEVNET_URL \
    --account $ACCOUNT_ADDRESS \
    --private-key $PRIVATE_KEY \
    2>&1 | grep -oE '0x[a-fA-F0-9]+' | head -1)
echo "HavilahTokenBridge class hash: $BRIDGE_CLASS_HASH"

# Declare MintableTokenMock
echo "Declaring MintableTokenMock..."
TOKEN_CLASS_HASH=$(starkli declare target/dev/havilah_token_bridge_MintableTokenMock.contract_class.json \
    --rpc $DEVNET_URL \
    --account $ACCOUNT_ADDRESS \
    --private-key $PRIVATE_KEY \
    2>&1 | grep -oE '0x[a-fA-F0-9]+' | head -1)
echo "MintableTokenMock class hash: $TOKEN_CLASS_HASH"

# Deploy HavilahTokenBridge with governor as the deployer account
echo "Deploying HavilahTokenBridge..."
BRIDGE_ADDRESS=$(starkli deploy $BRIDGE_CLASS_HASH $ACCOUNT_ADDRESS \
    --rpc $DEVNET_URL \
    --account $ACCOUNT_ADDRESS \
    --private-key $PRIVATE_KEY \
    2>&1 | grep -oE '0x[a-fA-F0-9]+' | tail -1)
echo "HavilahTokenBridge deployed at: $BRIDGE_ADDRESS"

# Deploy MintableTokenMock with bridge as the authorized minter
echo "Deploying MintableTokenMock..."
TOKEN_ADDRESS=$(starkli deploy $TOKEN_CLASS_HASH $BRIDGE_ADDRESS \
    --rpc $DEVNET_URL \
    --account $ACCOUNT_ADDRESS \
    --private-key $PRIVATE_KEY \
    2>&1 | grep -oE '0x[a-fA-F0-9]+' | tail -1)
echo "MintableTokenMock deployed at: $TOKEN_ADDRESS"

# Configure bridge with token address
echo "Setting token on bridge..."
starkli invoke $BRIDGE_ADDRESS set_token $TOKEN_ADDRESS \
    --rpc $DEVNET_URL \
    --account $ACCOUNT_ADDRESS \
    --private-key $PRIVATE_KEY

echo ""
echo "=========================================="
echo "L2 Deployment Complete"
echo "=========================================="
echo "Bridge Address: $BRIDGE_ADDRESS"
echo "Token Address: $TOKEN_ADDRESS"
echo "=========================================="

# Export for use in L1 deployment
echo "BRIDGE_ADDRESS=$BRIDGE_ADDRESS" > .l2_deployment
echo "TOKEN_ADDRESS=$TOKEN_ADDRESS" >> .l2_deployment
