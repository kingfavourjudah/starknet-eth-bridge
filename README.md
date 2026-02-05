# Havilah Token Bridge

A custom L1 ↔ L2 token bridge for moving tokens between Ethereum and Starknet.

## Overview

This bridge enables bidirectional token transfers:
- **L1 → L2 (Deposit)**: Burn tokens on Ethereum, mint on Starknet
- **L2 → L1 (Withdrawal)**: Burn tokens on Starknet, mint on Ethereum

## Architecture

### Starknet Contracts (L2)

- `HavilahTokenBridge` - Main bridge contract handling deposits and withdrawals
- `MintableTokenMock` - Mock token for testing (replace with actual ERC20 in production)

### Ethereum Contracts (L1)

- `HavilahTokenBridge` - L1 bridge contract
- `MintableTokenMock` - Mock token for testing
- `IStarknetMessaging` - Interface for Starknet Core Contract

## How It Works

### L1 → L2 (Deposit)

1. User calls `bridgeToL2(l2Recipient, amount)` on L1 bridge with ETH for message fee
2. L1 bridge burns tokens from the user
3. L1 bridge sends a message to the Starknet Core Contract
4. Starknet sequencer processes the message and invokes `handle_deposit` on L2 bridge
5. L2 bridge mints tokens to the recipient

**Timing**: Usually takes a few minutes.

### L2 → L1 (Withdrawal)

1. User calls `bridge_to_l1(l1_recipient, amount)` on L2 bridge
2. L2 bridge burns tokens from the user
3. L2 bridge sends a message via `send_message_to_l1_syscall`
4. Message is included in the next state update and proven on L1
5. User calls `consumeWithdrawal(l1Recipient, amount)` on L1 bridge
6. L1 bridge consumes the message and mints tokens to the recipient

**Timing**: Can take several hours due to proof generation and L1 finality.

## Building

### Starknet Contracts

```bash
# Install Scarb (Cairo package manager)
curl --proto '=https' --tlsv1.2 -sSf https://docs.swmansion.com/scarb/install.sh | sh

# Build contracts
scarb build
```

### Ethereum Contracts

```bash
cd solidity

# Install Foundry
curl -L https://foundry.paradigm.xyz | bash
foundryup

# Build contracts
forge build
```

## Deployment

### 1. Deploy L1 Contracts

```bash
cd solidity

# Deploy mock token (for testing)
forge create src/MintableTokenMock.sol:MintableTokenMock \
  --constructor-args <BRIDGE_ADDRESS> \
  --rpc-url <ETH_RPC_URL> \
  --private-key <PRIVATE_KEY>

# Deploy bridge
forge create src/HavilahTokenBridge.sol:HavilahTokenBridge \
  --constructor-args <STARKNET_CORE_ADDRESS> <GOVERNOR_ADDRESS> \
  --rpc-url <ETH_RPC_URL> \
  --private-key <PRIVATE_KEY>
```

### 2. Deploy L2 Contracts

```bash
# Declare and deploy using starkli
starkli declare target/dev/havilah_token_bridge_HavilahTokenBridge.contract_class.json
starkli deploy <CLASS_HASH> <GOVERNOR_ADDRESS>
```

### 3. Configure the Bridge

On L1:
```bash
# Set L2 bridge address
cast send <L1_BRIDGE> "setL2Bridge(uint256)" <L2_BRIDGE_ADDRESS>

# Set token address
cast send <L1_BRIDGE> "setToken(address)" <TOKEN_ADDRESS>

# Set L2 handler selector (sn_keccak("handle_deposit"))
cast send <L1_BRIDGE> "setL2HandlerSelector(uint256)" <SELECTOR>
```

On L2:
```bash
# Set L1 bridge address
starkli invoke <L2_BRIDGE> set_l1_bridge <L1_BRIDGE_ADDRESS>

# Set token address
starkli invoke <L2_BRIDGE> set_token <TOKEN_ADDRESS>
```

## Computing the L2 Handler Selector

The `handle_deposit` function selector is computed as:

```python
from starkware.crypto.signature.fast_pedersen_hash import pedersen_hash
from starkware.starknet.public.abi import get_selector_from_name

selector = get_selector_from_name("handle_deposit")
# Or manually: keccak256("handle_deposit") & (2^250 - 1)
```

## Starknet Core Contract Addresses

- **Mainnet**: `0xc662c410C0ECf747543f5bA90660f6ABeBD9C8c4`
- **Sepolia**: `0xE2Bb56ee936fd6433DC0F6e7e3b8365C906AA057`

## Security Considerations

1. **Governor Access**: Only the governor can configure bridge parameters
2. **Message Verification**: Both L1 and L2 contracts verify message origin
3. **Amount Validation**: Zero amounts are rejected
4. **Address Validation**: Zero addresses are rejected

## License

MIT
