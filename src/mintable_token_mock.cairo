use starknet::ContractAddress;

#[starknet::interface]
pub trait IMintableTokenMock<TContractState> {
    fn mint(ref self: TContractState, account: ContractAddress, amount: u256);
    fn burn(ref self: TContractState, account: ContractAddress, amount: u256);
    fn bridge(self: @TContractState) -> ContractAddress;
}

/// A mock token implementation for testing the Havilah bridge.
/// In a real deployment, this would be replaced with an actual ERC20 token.
#[starknet::contract]
pub mod MintableTokenMock {
    use core::num::traits::Zero;
    use starknet::{ContractAddress, get_caller_address};
    use starknet::storage::{StoragePointerReadAccess, StoragePointerWriteAccess};

    #[storage]
    pub struct Storage {
        /// The bridge contract address that is authorized to mint/burn tokens.
        pub bridge: ContractAddress,
    }

    #[event]
    #[derive(Drop, starknet::Event)]
    pub enum Event {
        Minted: Minted,
        Burned: Burned,
    }

    /// Emitted when tokens are minted.
    #[derive(Drop, starknet::Event)]
    pub struct Minted {
        #[key]
        pub account: ContractAddress,
        pub amount: u256,
    }

    /// Emitted when tokens are burned.
    #[derive(Drop, starknet::Event)]
    pub struct Burned {
        #[key]
        pub account: ContractAddress,
        pub amount: u256,
    }

    pub mod Errors {
        pub const INVALID_ADDRESS: felt252 = 'Invalid address';
        pub const UNAUTHORIZED: felt252 = 'Unauthorized';
    }

    #[constructor]
    fn constructor(ref self: ContractState, bridge: ContractAddress) {
        assert(bridge.is_non_zero(), Errors::INVALID_ADDRESS);
        self.bridge.write(bridge);
    }

    #[abi(embed_v0)]
    impl MintableTokenMockImpl of super::IMintableTokenMock<ContractState> {
        /// Mints tokens to the specified account.
        /// Can only be called by the authorized bridge contract.
        fn mint(ref self: ContractState, account: ContractAddress, amount: u256) {
            self._assert_only_bridge();
            self.emit(Minted { account, amount });
        }

        /// Burns tokens from the specified account.
        /// Can only be called by the authorized bridge contract.
        fn burn(ref self: ContractState, account: ContractAddress, amount: u256) {
            self._assert_only_bridge();
            self.emit(Burned { account, amount });
        }

        fn bridge(self: @ContractState) -> ContractAddress {
            self.bridge.read()
        }
    }

    #[generate_trait]
    impl Internal of InternalTrait {
        fn _assert_only_bridge(self: @ContractState) {
            assert(get_caller_address() == self.bridge.read(), Errors::UNAUTHORIZED);
        }
    }
}
