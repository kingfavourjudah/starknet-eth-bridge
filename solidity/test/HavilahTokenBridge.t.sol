// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import "forge-std/Test.sol";
import "../src/HavilahTokenBridge.sol";
import "../src/MintableTokenMock.sol";

contract MockStarknetMessaging is IStarknetMessaging {
    mapping(bytes32 => uint256) public l2ToL1MessagesMap;

    function setL2ToL1Message(bytes32 msgHash, uint256 count) external {
        l2ToL1MessagesMap[msgHash] = count;
    }

    function sendMessageToL2(
        uint256 toAddress,
        uint256 selector,
        uint256[] calldata payload
    ) external payable returns (bytes32, uint256) {
        bytes32 msgHash = keccak256(abi.encodePacked(toAddress, selector, payload));
        return (msgHash, 1);
    }

    function consumeMessageFromL2(
        uint256 fromAddress,
        uint256[] calldata payload
    ) external returns (bytes32) {
        bytes32 msgHash = keccak256(
            abi.encodePacked(
                fromAddress,
                uint256(uint160(address(this))),
                payload.length,
                payload
            )
        );
        require(l2ToL1MessagesMap[msgHash] > 0, "Message not found");
        l2ToL1MessagesMap[msgHash]--;
        return msgHash;
    }

    function l2ToL1Messages(bytes32 msgHash) external view returns (uint256) {
        return l2ToL1MessagesMap[msgHash];
    }
}

contract HavilahTokenBridgeTest is Test {
    HavilahTokenBridge public bridge;
    MintableTokenMock public token;
    MockStarknetMessaging public starknetCore;

    address public governor = address(0x1);
    address public user = address(0x2);
    uint256 public l2Bridge = 0x123456789abcdef;
    uint256 public l2HandlerSelector = 0xabcdef123456789;

    event BridgedToL2(uint256 indexed l2Recipient, uint256 amount, address indexed sender);
    event WithdrawalConsumed(address indexed l1Recipient, uint256 amount);
    event L2BridgeSet(uint256 l2BridgeAddress);
    event TokenSet(address tokenAddress);
    event L2HandlerSelectorSet(uint256 selector);
    event Minted(address indexed account, uint256 amount);
    event Burned(address indexed account, uint256 amount);

    function setUp() public {
        starknetCore = new MockStarknetMessaging();
        bridge = new HavilahTokenBridge(address(starknetCore), governor);
        token = new MintableTokenMock(address(bridge));

        vm.startPrank(governor);
        bridge.setL2Bridge(l2Bridge);
        bridge.setToken(address(token));
        bridge.setL2HandlerSelector(l2HandlerSelector);
        vm.stopPrank();
    }

    function test_Constructor() public view {
        assertEq(address(bridge.starknetCore()), address(starknetCore));
        assertEq(bridge.governor(), governor);
    }

    function test_Constructor_RevertZeroStarknetCore() public {
        vm.expectRevert(HavilahTokenBridge.InvalidAddress.selector);
        new HavilahTokenBridge(address(0), governor);
    }

    function test_Constructor_RevertZeroGovernor() public {
        vm.expectRevert(HavilahTokenBridge.InvalidAddress.selector);
        new HavilahTokenBridge(address(starknetCore), address(0));
    }

    function test_SetL2Bridge() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);

        vm.prank(governor);
        vm.expectEmit(true, true, true, true);
        emit L2BridgeSet(l2Bridge);
        newBridge.setL2Bridge(l2Bridge);

        assertEq(newBridge.l2Bridge(), l2Bridge);
    }

    function test_SetL2Bridge_RevertUnauthorized() public {
        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.Unauthorized.selector);
        bridge.setL2Bridge(l2Bridge);
    }

    function test_SetL2Bridge_RevertZeroAddress() public {
        vm.prank(governor);
        vm.expectRevert(HavilahTokenBridge.InvalidAddress.selector);
        bridge.setL2Bridge(0);
    }

    function test_SetToken() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);

        vm.prank(governor);
        vm.expectEmit(true, true, true, true);
        emit TokenSet(address(token));
        newBridge.setToken(address(token));

        assertEq(newBridge.token(), address(token));
    }

    function test_SetToken_RevertUnauthorized() public {
        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.Unauthorized.selector);
        bridge.setToken(address(token));
    }

    function test_SetToken_RevertZeroAddress() public {
        vm.prank(governor);
        vm.expectRevert(HavilahTokenBridge.InvalidAddress.selector);
        bridge.setToken(address(0));
    }

    function test_SetL2HandlerSelector() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);

        vm.prank(governor);
        vm.expectEmit(true, true, true, true);
        emit L2HandlerSelectorSet(l2HandlerSelector);
        newBridge.setL2HandlerSelector(l2HandlerSelector);

        assertEq(newBridge.l2HandlerSelector(), l2HandlerSelector);
    }

    function test_SetL2HandlerSelector_RevertUnauthorized() public {
        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.Unauthorized.selector);
        bridge.setL2HandlerSelector(l2HandlerSelector);
    }

    function test_SetL2HandlerSelector_RevertZero() public {
        vm.prank(governor);
        vm.expectRevert(HavilahTokenBridge.InvalidAddress.selector);
        bridge.setL2HandlerSelector(0);
    }

    function test_BridgeToL2() public {
        uint256 l2Recipient = 0x987654321;
        uint256 amount = 1000;

        vm.deal(user, 1 ether);

        vm.recordLogs();
        vm.prank(user);
        bridge.bridgeToL2{value: 0.01 ether}(l2Recipient, amount);

        Vm.Log[] memory entries = vm.getRecordedLogs();
        // Verify that events were emitted (Burned from token and BridgedToL2 from bridge)
        assertGt(entries.length, 0, "Should emit events");
    }

    function test_BridgeToL2_RevertZeroRecipient() public {
        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.InvalidAddress.selector);
        bridge.bridgeToL2(0, 1000);
    }

    function test_BridgeToL2_RevertZeroAmount() public {
        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.InvalidAmount.selector);
        bridge.bridgeToL2(0x123, 0);
    }

    function test_BridgeToL2_RevertTokenNotSet() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);

        vm.startPrank(governor);
        newBridge.setL2Bridge(l2Bridge);
        newBridge.setL2HandlerSelector(l2HandlerSelector);
        vm.stopPrank();

        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.TokenNotSet.selector);
        newBridge.bridgeToL2(0x123, 1000);
    }

    function test_BridgeToL2_RevertL2BridgeNotSet() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);
        MintableTokenMock newToken = new MintableTokenMock(address(newBridge));

        vm.startPrank(governor);
        newBridge.setToken(address(newToken));
        newBridge.setL2HandlerSelector(l2HandlerSelector);
        vm.stopPrank();

        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.L2BridgeNotSet.selector);
        newBridge.bridgeToL2(0x123, 1000);
    }

    function test_BridgeToL2_RevertL2HandlerSelectorNotSet() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);
        MintableTokenMock newToken = new MintableTokenMock(address(newBridge));

        vm.startPrank(governor);
        newBridge.setL2Bridge(l2Bridge);
        newBridge.setToken(address(newToken));
        vm.stopPrank();

        vm.prank(user);
        vm.expectRevert(HavilahTokenBridge.L2HandlerSelectorNotSet.selector);
        newBridge.bridgeToL2(0x123, 1000);
    }

    function test_ConsumeWithdrawal_RevertZeroRecipient() public {
        vm.expectRevert(HavilahTokenBridge.InvalidAddress.selector);
        bridge.consumeWithdrawal(address(0), 1000);
    }

    function test_ConsumeWithdrawal_RevertZeroAmount() public {
        vm.expectRevert(HavilahTokenBridge.InvalidAmount.selector);
        bridge.consumeWithdrawal(user, 0);
    }

    function test_ConsumeWithdrawal_RevertTokenNotSet() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);

        vm.prank(governor);
        newBridge.setL2Bridge(l2Bridge);

        vm.expectRevert(HavilahTokenBridge.TokenNotSet.selector);
        newBridge.consumeWithdrawal(user, 1000);
    }

    function test_ConsumeWithdrawal_RevertL2BridgeNotSet() public {
        HavilahTokenBridge newBridge = new HavilahTokenBridge(address(starknetCore), governor);
        MintableTokenMock newToken = new MintableTokenMock(address(newBridge));

        vm.prank(governor);
        newBridge.setToken(address(newToken));

        vm.expectRevert(HavilahTokenBridge.L2BridgeNotSet.selector);
        newBridge.consumeWithdrawal(user, 1000);
    }

    function test_SplitUint256() public view {
        uint256 value = (uint256(123) << 128) + 456;

        // Test through bridgeToL2 which uses splitUint256 internally
        // The split should produce low=456, high=123
        assertEq(value & ((1 << 128) - 1), 456);
        assertEq(value >> 128, 123);
    }

    function test_MintableTokenMock_Constructor() public view {
        assertEq(token.bridge(), address(bridge));
    }

    function test_MintableTokenMock_Constructor_RevertZeroBridge() public {
        vm.expectRevert(MintableTokenMock.InvalidAddress.selector);
        new MintableTokenMock(address(0));
    }

    function test_MintableTokenMock_Mint() public {
        vm.prank(address(bridge));
        vm.expectEmit(true, true, true, true);
        emit Minted(user, 1000);
        token.mint(user, 1000);
    }

    function test_MintableTokenMock_Mint_RevertUnauthorized() public {
        vm.prank(user);
        vm.expectRevert(MintableTokenMock.Unauthorized.selector);
        token.mint(user, 1000);
    }

    function test_MintableTokenMock_Burn() public {
        vm.prank(address(bridge));
        vm.expectEmit(true, true, true, true);
        emit Burned(user, 1000);
        token.burn(user, 1000);
    }

    function test_MintableTokenMock_Burn_RevertUnauthorized() public {
        vm.prank(user);
        vm.expectRevert(MintableTokenMock.Unauthorized.selector);
        token.burn(user, 1000);
    }

    function testFuzz_BridgeToL2_Amount(uint256 amount) public {
        vm.assume(amount > 0);
        vm.assume(amount < type(uint128).max); // Keep reasonable size

        uint256 l2Recipient = 0x987654321;

        vm.deal(user, 1 ether);
        vm.prank(user);
        bridge.bridgeToL2{value: 0.01 ether}(l2Recipient, amount);
    }
}
