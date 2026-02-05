// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./IMintableToken.sol";
import "./IStarknetMessaging.sol";

/// @title HavilahTokenBridge
/// @notice L1 bridge contract for moving tokens between Ethereum and Starknet
/// @dev Uses the Starknet Core Contract's messaging system for cross-chain communication
contract HavilahTokenBridge {
    /// @notice The Starknet Core Contract for L1-L2 messaging
    IStarknetMessaging public immutable starknetCore;

    /// @notice The governor address that can configure the bridge
    address public governor;

    /// @notice The L2 bridge contract address on Starknet
    uint256 public l2Bridge;

    /// @notice The L1 token contract address
    address public token;

    /// @notice The selector for the handle_deposit function on L2
    /// @dev Computed as: sn_keccak("handle_deposit")
    uint256 public l2HandlerSelector;

    /// @notice Emitted when tokens are bridged to L2
    /// @param l2Recipient The Starknet address receiving the tokens
    /// @param amount The amount of tokens bridged
    /// @param sender The L1 address that initiated the bridge
    event BridgedToL2(uint256 indexed l2Recipient, uint256 amount, address indexed sender);

    /// @notice Emitted when a withdrawal from L2 is consumed
    /// @param l1Recipient The Ethereum address receiving the tokens
    /// @param amount The amount of tokens received
    event WithdrawalConsumed(address indexed l1Recipient, uint256 amount);

    /// @notice Emitted when the L2 bridge address is set
    /// @param l2BridgeAddress The new L2 bridge address
    event L2BridgeSet(uint256 l2BridgeAddress);

    /// @notice Emitted when the token address is set
    /// @param tokenAddress The new token address
    event TokenSet(address tokenAddress);

    /// @notice Emitted when the L2 handler selector is set
    /// @param selector The new handler selector
    event L2HandlerSelectorSet(uint256 selector);

    /// @notice Thrown when an invalid (zero) address is provided
    error InvalidAddress();

    /// @notice Thrown when an invalid (zero) amount is provided
    error InvalidAmount();

    /// @notice Thrown when a non-governor attempts a restricted action
    error Unauthorized();

    /// @notice Thrown when the token is not configured
    error TokenNotSet();

    /// @notice Thrown when the L2 bridge is not configured
    error L2BridgeNotSet();

    /// @notice Thrown when the L2 handler selector is not configured
    error L2HandlerSelectorNotSet();

    /// @notice Creates a new Havilah bridge
    /// @param _starknetCore The address of the Starknet Core Contract
    /// @param _governor The address of the bridge governor
    constructor(address _starknetCore, address _governor) {
        if (_starknetCore == address(0) || _governor == address(0)) {
            revert InvalidAddress();
        }
        starknetCore = IStarknetMessaging(_starknetCore);
        governor = _governor;
    }

    /// @notice Restricts function access to the governor only
    modifier onlyGovernor() {
        if (msg.sender != governor) {
            revert Unauthorized();
        }
        _;
    }

    /// @notice Bridges tokens from L1 to L2
    /// @param l2Recipient The Starknet address to receive the tokens
    /// @param amount The amount of tokens to bridge
    /// @dev Burns tokens on L1 and sends a message to L2 to mint them
    function bridgeToL2(uint256 l2Recipient, uint256 amount) external payable {
        if (l2Recipient == 0) {
            revert InvalidAddress();
        }
        if (amount == 0) {
            revert InvalidAmount();
        }
        if (token == address(0)) {
            revert TokenNotSet();
        }
        if (l2Bridge == 0) {
            revert L2BridgeNotSet();
        }
        if (l2HandlerSelector == 0) {
            revert L2HandlerSelectorNotSet();
        }

        // Burn tokens on L1
        IMintableToken(token).burn(msg.sender, amount);

        // Prepare payload for L2
        // Format: [l2_recipient, amount_low, amount_high]
        (uint256 amountLow, uint256 amountHigh) = splitUint256(amount);
        uint256[] memory payload = new uint256[](3);
        payload[0] = l2Recipient;
        payload[1] = amountLow;
        payload[2] = amountHigh;

        // Send message to L2 (requires ETH for the L1->L2 message fee)
        starknetCore.sendMessageToL2{value: msg.value}(
            l2Bridge,
            l2HandlerSelector,
            payload
        );

        emit BridgedToL2(l2Recipient, amount, msg.sender);
    }

    /// @notice Consumes a withdrawal message from L2 and mints tokens on L1
    /// @param l1Recipient The Ethereum address to receive the tokens
    /// @param amount The amount of tokens to mint
    /// @dev The message must have been sent from L2 and proven on L1
    function consumeWithdrawal(address l1Recipient, uint256 amount) external {
        if (l1Recipient == address(0)) {
            revert InvalidAddress();
        }
        if (amount == 0) {
            revert InvalidAmount();
        }
        if (token == address(0)) {
            revert TokenNotSet();
        }
        if (l2Bridge == 0) {
            revert L2BridgeNotSet();
        }

        // Prepare expected payload from L2
        // Format: [l1_recipient, amount_low, amount_high]
        (uint256 amountLow, uint256 amountHigh) = splitUint256(amount);
        uint256[] memory payload = new uint256[](3);
        payload[0] = uint256(uint160(l1Recipient));
        payload[1] = amountLow;
        payload[2] = amountHigh;

        // Consume the message from L2 (reverts if message doesn't exist)
        starknetCore.consumeMessageFromL2(l2Bridge, payload);

        // Mint tokens on L1
        IMintableToken(token).mint(l1Recipient, amount);

        emit WithdrawalConsumed(l1Recipient, amount);
    }

    /// @notice Sets the L2 bridge contract address
    /// @param _l2Bridge The Starknet address of the L2 bridge contract
    function setL2Bridge(uint256 _l2Bridge) external onlyGovernor {
        if (_l2Bridge == 0) {
            revert InvalidAddress();
        }
        l2Bridge = _l2Bridge;
        emit L2BridgeSet(_l2Bridge);
    }

    /// @notice Sets the L1 token contract address
    /// @param _token The address of the token contract
    function setToken(address _token) external onlyGovernor {
        if (_token == address(0)) {
            revert InvalidAddress();
        }
        token = _token;
        emit TokenSet(_token);
    }

    /// @notice Sets the L2 handler function selector
    /// @param _selector The selector for the handle_deposit function on L2
    /// @dev Compute with: sn_keccak("handle_deposit") & 2^250 - 1
    function setL2HandlerSelector(uint256 _selector) external onlyGovernor {
        if (_selector == 0) {
            revert InvalidAddress();
        }
        l2HandlerSelector = _selector;
        emit L2HandlerSelectorSet(_selector);
    }

    /// @notice Splits a uint256 into two 128-bit values for Starknet compatibility
    /// @param value The uint256 value to split
    /// @return low The lower 128 bits
    /// @return high The upper 128 bits
    function splitUint256(uint256 value) internal pure returns (uint256 low, uint256 high) {
        low = value & ((1 << 128) - 1);
        high = value >> 128;
    }
}
