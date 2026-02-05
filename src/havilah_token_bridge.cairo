use starknet::{ContractAddress, EthAddress};

/// Represents any type of token that can be minted/burned.
/// In a real contract this would probably be an ERC20 contract,
/// but here it's represented as a generic token for simplicity.
#[starknet::interface]
pub trait IMintableToken<TContractState> {
    fn mint(ref self: TContractState, account: ContractAddress, amount: u256);
    fn burn(ref self: TContractState, account: ContractAddress, amount: u256);
}

#[starknet::interface]
pub trait IHavilahTokenBridge<TContractState> {
    /// Initiates a withdrawal of tokens to L1.
    fn bridge_to_l1(ref self: TContractState, l1_recipient: EthAddress, amount: u256);
    /// Sets the L1 bridge contract address (governor only).
    fn set_l1_bridge(ref self: TContractState, l1_bridge_address: EthAddress);
    /// Sets the L2 token contract address (governor only).
    fn set_token(ref self: TContractState, l2_token_address: ContractAddress);
    /// Returns the governor address.
    fn governor(self: @TContractState) -> ContractAddress;
    /// Returns the L1 bridge address.
    fn l1_bridge(self: @TContractState) -> felt252;
    /// Returns the L2 token address.
    fn l2_token(self: @TContractState) -> ContractAddress;
}

#[starknet::contract]
pub mod HavilahTokenBridge {
    use core::num::traits::Zero;
    use starknet::{ContractAddress, EthAddress, get_caller_address, syscalls, SyscallResultTrait};
    use starknet::storage::{StoragePointerReadAccess, StoragePointerWriteAccess};
    use super::{IMintableTokenDispatcher, IMintableTokenDispatcherTrait};

    #[storage]
    pub struct Storage {
        /// The address of the L2 governor of this contract.
        /// Only the governor can set the other storage variables.
        pub governor: ContractAddress,
        /// The L1 bridge address. Zero when unset.
        pub l1_bridge: felt252,
        /// The L2 token contract address. Zero when unset.
        pub l2_token: ContractAddress,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        WithdrawInitiated: WithdrawInitiated,
        DepositHandled: DepositHandled,
        L1BridgeSet: L1BridgeSet,
        L2TokenSet: L2TokenSet,
    }

    /// Emitted when bridge_to_l1 is called.
    #[derive(Drop, starknet::Event)]
    pub struct WithdrawInitiated {
        /// The L1 recipient address.
        #[key]
        pub l1_recipient: EthAddress,
        /// The amount being withdrawn.
        pub amount: u256,
        /// The address that initiated the withdrawal.
        #[key]
        pub caller_address: ContractAddress,
    }

    /// Emitted when handle_deposit is called (L1 -> L2 deposit).
    #[derive(Drop, starknet::Event)]
    pub struct DepositHandled {
        /// The L2 recipient address.
        #[key]
        pub account: ContractAddress,
        /// The amount deposited.
        pub amount: u256,
    }

    /// Emitted when set_l1_bridge is called.
    #[derive(Drop, starknet::Event)]
    pub struct L1BridgeSet {
        /// The new L1 bridge address.
        pub l1_bridge_address: EthAddress,
    }

    /// Emitted when set_token is called.
    #[derive(Drop, starknet::Event)]
    pub struct L2TokenSet {
        /// The new L2 token address.
        pub l2_token_address: ContractAddress,
    }

    pub mod Errors {
        pub const EXPECTED_FROM_BRIDGE_ONLY: felt252 = 'Expected from bridge only';
        pub const INVALID_ADDRESS: felt252 = 'Invalid address';
        pub const INVALID_AMOUNT: felt252 = 'Invalid amount';
        pub const UNAUTHORIZED: felt252 = 'Unauthorized';
        pub const TOKEN_NOT_SET: felt252 = 'Token not set';
        pub const L1_BRIDGE_NOT_SET: felt252 = 'L1 bridge address not set';
    }

    #[constructor]
    fn constructor(ref self: ContractState, governor: ContractAddress) {
        assert(governor.is_non_zero(), Errors::INVALID_ADDRESS);
        self.governor.write(governor);
    }

    #[abi(embed_v0)]
    impl HavilahTokenBridgeImpl of super::IHavilahTokenBridge<ContractState> {
        /// Initiates a withdrawal of tokens to L1.
        /// Burns tokens on L2 and sends a message to L1 to mint them there.
        fn bridge_to_l1(ref self: ContractState, l1_recipient: EthAddress, amount: u256) {
            assert(l1_recipient.is_non_zero(), Errors::INVALID_ADDRESS);
            assert(amount.is_non_zero(), Errors::INVALID_AMOUNT);
            self._assert_l1_bridge_set();
            self._assert_token_set();

            // Burn tokens on L2
            let caller_address = get_caller_address();
            IMintableTokenDispatcher { contract_address: self.l2_token.read() }
                .burn(caller_address, amount);

            // Send the message to L1 to mint tokens there.
            // Payload format: [l1_recipient, amount_low, amount_high]
            let mut payload: Array<felt252> = array![
                l1_recipient.into(), amount.low.into(), amount.high.into(),
            ];
            syscalls::send_message_to_l1_syscall(self.l1_bridge.read(), payload.span())
                .unwrap_syscall();

            self.emit(WithdrawInitiated { l1_recipient, amount, caller_address });
        }

        /// Sets the L1 bridge contract address.
        /// Can only be called by the governor.
        fn set_l1_bridge(ref self: ContractState, l1_bridge_address: EthAddress) {
            self._assert_only_governor();
            assert(l1_bridge_address.is_non_zero(), Errors::INVALID_ADDRESS);

            self.l1_bridge.write(l1_bridge_address.into());
            self.emit(L1BridgeSet { l1_bridge_address });
        }

        /// Sets the L2 token contract address.
        /// Can only be called by the governor.
        fn set_token(ref self: ContractState, l2_token_address: ContractAddress) {
            self._assert_only_governor();
            assert(l2_token_address.is_non_zero(), Errors::INVALID_ADDRESS);

            self.l2_token.write(l2_token_address);
            self.emit(L2TokenSet { l2_token_address });
        }

        fn governor(self: @ContractState) -> ContractAddress {
            self.governor.read()
        }

        fn l1_bridge(self: @ContractState) -> felt252 {
            self.l1_bridge.read()
        }

        fn l2_token(self: @ContractState) -> ContractAddress {
            self.l2_token.read()
        }
    }

    #[generate_trait]
    impl Internal of InternalTrait {
        fn _assert_only_governor(self: @ContractState) {
            assert(get_caller_address() == self.governor.read(), Errors::UNAUTHORIZED);
        }

        fn _assert_token_set(self: @ContractState) {
            assert(self.l2_token.read().is_non_zero(), Errors::TOKEN_NOT_SET);
        }

        fn _assert_l1_bridge_set(self: @ContractState) {
            assert(self.l1_bridge.read().is_non_zero(), Errors::L1_BRIDGE_NOT_SET);
        }
    }

    /// L1 handler function that processes deposits from L1.
    /// This function is automatically called by the Starknet sequencer
    /// when a message is received from L1.
    #[l1_handler]
    pub fn handle_deposit(
        ref self: ContractState, from_address: felt252, account: ContractAddress, amount: u256,
    ) {
        // Verify the message is from the authorized L1 bridge
        assert(from_address == self.l1_bridge.read(), Errors::EXPECTED_FROM_BRIDGE_ONLY);
        assert(account.is_non_zero(), Errors::INVALID_ADDRESS);
        assert(amount.is_non_zero(), Errors::INVALID_AMOUNT);
        self._assert_token_set();

        // Mint tokens on L2 to the recipient
        IMintableTokenDispatcher { contract_address: self.l2_token.read() }.mint(account, amount);

        self.emit(Event::DepositHandled(DepositHandled { account, amount }));
    }
}
