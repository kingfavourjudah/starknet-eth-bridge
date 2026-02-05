// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Script.sol";
import "../src/HavilahTokenBridge.sol";
import "../src/MintableTokenMock.sol";
import "../test/HavilahTokenBridge.t.sol";

contract DeployScript is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        vm.startBroadcast(deployerPrivateKey);

        // Deploy Mock Starknet Core
        MockStarknetMessaging starknetCore = new MockStarknetMessaging();
        console.log("MockStarknetMessaging deployed at:", address(starknetCore));

        // Deploy HavilahTokenBridge
        HavilahTokenBridge bridge = new HavilahTokenBridge(address(starknetCore), deployer);
        console.log("HavilahTokenBridge deployed at:", address(bridge));

        // Deploy MintableTokenMock
        MintableTokenMock token = new MintableTokenMock(address(bridge));
        console.log("MintableTokenMock deployed at:", address(token));

        // Configure bridge
        bridge.setToken(address(token));
        console.log("Token set on bridge");

        // Set a mock L2 bridge address and handler selector for testing
        bridge.setL2Bridge(0x123456789);
        bridge.setL2HandlerSelector(0x02d757788a8d8d6f21d1cd40bce38a8222d70654214e96ff95d8086e684fbee5);
        console.log("L2 bridge and handler selector configured");

        vm.stopBroadcast();

        console.log("");
        console.log("Deployment Summary:");
        console.log("  Starknet Core (Mock):", address(starknetCore));
        console.log("  Bridge:", address(bridge));
        console.log("  Token:", address(token));
        console.log("  Governor:", deployer);
    }
}
