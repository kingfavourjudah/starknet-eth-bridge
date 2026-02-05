// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

/// @title IMintableTokenEvents
/// @notice Events emitted by mintable token contracts in the Havilah bridge
interface IMintableTokenEvents {
    /// @notice Emitted when tokens are minted to an account
    /// @param account The address receiving the minted tokens
    /// @param amount The amount of tokens minted
    event Minted(address indexed account, uint256 amount);

    /// @notice Emitted when tokens are burned from an account
    /// @param account The address whose tokens were burned
    /// @param amount The amount of tokens burned
    event Burned(address indexed account, uint256 amount);
}
