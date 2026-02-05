// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "./IMintableToken.sol";

/// @title MintableTokenMock
/// @notice A mock token implementation for testing the Havilah bridge
/// @dev In production, this would be replaced with an actual ERC20 implementation
contract MintableTokenMock is IMintableToken {
    /// @notice The bridge contract address authorized to mint/burn tokens
    address public bridge;

    /// @notice Thrown when an invalid (zero) address is provided
    error InvalidAddress();

    /// @notice Thrown when a non-bridge address attempts to mint/burn
    error Unauthorized();

    /// @notice Creates a new mock token with the specified bridge
    /// @param _bridge The bridge contract address that can mint/burn tokens
    constructor(address _bridge) {
        if (_bridge == address(0)) {
            revert InvalidAddress();
        }
        bridge = _bridge;
    }

    /// @notice Restricts function access to the bridge contract only
    modifier onlyBridge() {
        if (bridge != msg.sender) {
            revert Unauthorized();
        }
        _;
    }

    /// @inheritdoc IMintableToken
    function mint(address account, uint256 amount) external onlyBridge {
        emit Minted(account, amount);
    }

    /// @inheritdoc IMintableToken
    function burn(address account, uint256 amount) external onlyBridge {
        emit Burned(account, amount);
    }
}
