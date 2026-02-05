// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./IMintableTokenEvents.sol";

/// @title IMintableToken
/// @notice Interface for tokens that can be minted and burned by the Havilah bridge
interface IMintableToken is IMintableTokenEvents {
    /// @notice Mints tokens to the specified account
    /// @param account The address to receive the minted tokens
    /// @param amount The amount of tokens to mint
    function mint(address account, uint256 amount) external;

    /// @notice Burns tokens from the specified account
    /// @param account The address whose tokens will be burned
    /// @param amount The amount of tokens to burn
    function burn(address account, uint256 amount) external;
}
