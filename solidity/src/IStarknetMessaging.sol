// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.0;

/// @title IStarknetMessaging
/// @notice Interface for the Starknet Core Contract messaging functions
/// @dev This is a simplified interface containing only the functions needed for the Havilah bridge
interface IStarknetMessaging {
    /// @notice Sends a message to an L2 contract
    /// @param toAddress The L2 contract address to receive the message
    /// @param selector The function selector to call on L2
    /// @param payload The message payload
    /// @return msgHash The hash of the message
    /// @return nonce The message nonce
    function sendMessageToL2(
        uint256 toAddress,
        uint256 selector,
        uint256[] calldata payload
    ) external payable returns (bytes32 msgHash, uint256 nonce);

    /// @notice Consumes a message sent from L2 to L1
    /// @param fromAddress The L2 contract address that sent the message
    /// @param payload The message payload
    /// @return msgHash The hash of the consumed message
    function consumeMessageFromL2(
        uint256 fromAddress,
        uint256[] calldata payload
    ) external returns (bytes32 msgHash);

    /// @notice Returns the count of pending L2 to L1 messages
    /// @param msgHash The hash of the message
    /// @return The count of pending messages with this hash
    function l2ToL1Messages(bytes32 msgHash) external view returns (uint256);
}
