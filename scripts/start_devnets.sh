#!/bin/bash
# Start both L1 and L2 devnets

echo "Starting Ethereum devnet (anvil)..."
anvil --host 0.0.0.0 --port 8545 &
ANVIL_PID=$!

echo "Starting Starknet devnet..."
starknet-devnet --host 0.0.0.0 --port 5050 --seed 0 &
DEVNET_PID=$!

echo ""
echo "Devnets started:"
echo "  Anvil (L1): http://127.0.0.1:8545 (PID: $ANVIL_PID)"
echo "  Starknet (L2): http://127.0.0.1:5050 (PID: $DEVNET_PID)"
echo ""
echo "Press Ctrl+C to stop both devnets"

# Handle cleanup
cleanup() {
    echo "Stopping devnets..."
    kill $ANVIL_PID 2>/dev/null
    kill $DEVNET_PID 2>/dev/null
    exit 0
}

trap cleanup SIGINT SIGTERM

# Wait for both processes
wait
