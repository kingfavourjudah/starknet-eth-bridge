#[cfg(test)]
mod tests {
    use core::num::traits::Zero;
    use starknet::{ContractAddress, EthAddress, contract_address_const};
    use snforge_std::{
        declare, ContractClassTrait, DeclareResultTrait, start_cheat_caller_address,
        stop_cheat_caller_address, spy_events, EventSpyAssertionsTrait,
    };

    use havilah_token_bridge::havilah_token_bridge::{
        IHavilahTokenBridgeDispatcher, IHavilahTokenBridgeDispatcherTrait,
        HavilahTokenBridge::{Event, WithdrawInitiated, DepositHandled, L1BridgeSet, L2TokenSet},
    };
    use havilah_token_bridge::mintable_token_mock::{
        IMintableTokenMockDispatcher, IMintableTokenMockDispatcherTrait,
        MintableTokenMock::{Event as TokenEvent, Minted, Burned},
    };

    fn GOVERNOR() -> ContractAddress {
        contract_address_const::<'GOVERNOR'>()
    }

    fn USER() -> ContractAddress {
        contract_address_const::<'USER'>()
    }

    fn L1_BRIDGE() -> EthAddress {
        0x1234567890abcdef1234567890abcdef12345678_felt252.try_into().unwrap()
    }

    fn L1_RECIPIENT() -> EthAddress {
        0xabcdef1234567890abcdef1234567890abcdef12_felt252.try_into().unwrap()
    }

    fn deploy_bridge(governor: ContractAddress) -> IHavilahTokenBridgeDispatcher {
        let contract = declare("HavilahTokenBridge").unwrap().contract_class();
        let constructor_args = array![governor.into()];
        let (contract_address, _) = contract.deploy(@constructor_args).unwrap();
        IHavilahTokenBridgeDispatcher { contract_address }
    }

    fn deploy_mock_token(bridge: ContractAddress) -> IMintableTokenMockDispatcher {
        let contract = declare("MintableTokenMock").unwrap().contract_class();
        let constructor_args = array![bridge.into()];
        let (contract_address, _) = contract.deploy(@constructor_args).unwrap();
        IMintableTokenMockDispatcher { contract_address }
    }

    #[test]
    fn test_constructor() {
        let bridge = deploy_bridge(GOVERNOR());
        assert(bridge.governor() == GOVERNOR(), 'Wrong governor');
        assert(bridge.l1_bridge() == 0, 'L1 bridge should be zero');
        assert(bridge.l2_token().is_zero(), 'L2 token should be zero');
    }

    #[test]
    #[should_panic]
    fn test_constructor_zero_governor() {
        // Deployment fails because constructor panics with "Invalid address"
        deploy_bridge(contract_address_const::<0>());
    }

    #[test]
    fn test_set_l1_bridge() {
        let bridge = deploy_bridge(GOVERNOR());
        let mut spy = spy_events();

        start_cheat_caller_address(bridge.contract_address, GOVERNOR());
        bridge.set_l1_bridge(L1_BRIDGE());
        stop_cheat_caller_address(bridge.contract_address);

        assert(bridge.l1_bridge() == L1_BRIDGE().into(), 'L1 bridge not set');

        spy
            .assert_emitted(
                @array![
                    (
                        bridge.contract_address,
                        Event::L1BridgeSet(L1BridgeSet { l1_bridge_address: L1_BRIDGE() }),
                    ),
                ],
            );
    }

    #[test]
    #[should_panic(expected: 'Unauthorized')]
    fn test_set_l1_bridge_unauthorized() {
        let bridge = deploy_bridge(GOVERNOR());

        start_cheat_caller_address(bridge.contract_address, USER());
        bridge.set_l1_bridge(L1_BRIDGE());
    }

    #[test]
    #[should_panic(expected: 'Invalid address')]
    fn test_set_l1_bridge_zero_address() {
        let bridge = deploy_bridge(GOVERNOR());

        start_cheat_caller_address(bridge.contract_address, GOVERNOR());
        let zero_eth: EthAddress = 0_felt252.try_into().unwrap();
        bridge.set_l1_bridge(zero_eth);
    }

    #[test]
    fn test_set_token() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);
        let mut spy = spy_events();

        start_cheat_caller_address(bridge.contract_address, GOVERNOR());
        bridge.set_token(mock_token.contract_address);
        stop_cheat_caller_address(bridge.contract_address);

        assert(bridge.l2_token() == mock_token.contract_address, 'L2 token not set');

        spy
            .assert_emitted(
                @array![
                    (
                        bridge.contract_address,
                        Event::L2TokenSet(
                            L2TokenSet { l2_token_address: mock_token.contract_address },
                        ),
                    ),
                ],
            );
    }

    #[test]
    #[should_panic(expected: 'Unauthorized')]
    fn test_set_token_unauthorized() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);

        start_cheat_caller_address(bridge.contract_address, USER());
        bridge.set_token(mock_token.contract_address);
    }

    #[test]
    fn test_mock_token_deployment() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);

        assert(mock_token.bridge() == bridge.contract_address, 'Wrong bridge address');
    }

    #[test]
    fn test_mock_token_mint() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);
        let mut spy = spy_events();

        start_cheat_caller_address(mock_token.contract_address, bridge.contract_address);
        mock_token.mint(USER(), 1000_u256);
        stop_cheat_caller_address(mock_token.contract_address);

        spy
            .assert_emitted(
                @array![
                    (mock_token.contract_address, TokenEvent::Minted(Minted { account: USER(), amount: 1000_u256 })),
                ],
            );
    }

    #[test]
    fn test_mock_token_burn() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);
        let mut spy = spy_events();

        start_cheat_caller_address(mock_token.contract_address, bridge.contract_address);
        mock_token.burn(USER(), 500_u256);
        stop_cheat_caller_address(mock_token.contract_address);

        spy
            .assert_emitted(
                @array![
                    (mock_token.contract_address, TokenEvent::Burned(Burned { account: USER(), amount: 500_u256 })),
                ],
            );
    }

    #[test]
    #[should_panic(expected: 'Unauthorized')]
    fn test_mock_token_mint_unauthorized() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);

        start_cheat_caller_address(mock_token.contract_address, USER());
        mock_token.mint(USER(), 1000_u256);
    }

    #[test]
    #[should_panic(expected: 'Unauthorized')]
    fn test_mock_token_burn_unauthorized() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);

        start_cheat_caller_address(mock_token.contract_address, USER());
        mock_token.burn(USER(), 500_u256);
    }

    #[test]
    #[should_panic(expected: 'L1 bridge address not set')]
    fn test_bridge_to_l1_without_l1_bridge() {
        let bridge = deploy_bridge(GOVERNOR());
        let mock_token = deploy_mock_token(bridge.contract_address);

        start_cheat_caller_address(bridge.contract_address, GOVERNOR());
        bridge.set_token(mock_token.contract_address);
        stop_cheat_caller_address(bridge.contract_address);

        start_cheat_caller_address(bridge.contract_address, USER());
        bridge.bridge_to_l1(L1_RECIPIENT(), 1000_u256);
    }

    #[test]
    #[should_panic(expected: 'Token not set')]
    fn test_bridge_to_l1_without_token() {
        let bridge = deploy_bridge(GOVERNOR());

        start_cheat_caller_address(bridge.contract_address, GOVERNOR());
        bridge.set_l1_bridge(L1_BRIDGE());
        stop_cheat_caller_address(bridge.contract_address);

        start_cheat_caller_address(bridge.contract_address, USER());
        bridge.bridge_to_l1(L1_RECIPIENT(), 1000_u256);
    }

    #[test]
    #[should_panic(expected: 'Invalid address')]
    fn test_bridge_to_l1_zero_recipient() {
        let bridge = deploy_bridge(GOVERNOR());

        start_cheat_caller_address(bridge.contract_address, USER());
        let zero_eth: EthAddress = 0_felt252.try_into().unwrap();
        bridge.bridge_to_l1(zero_eth, 1000_u256);
    }

    #[test]
    #[should_panic(expected: 'Invalid amount')]
    fn test_bridge_to_l1_zero_amount() {
        let bridge = deploy_bridge(GOVERNOR());

        start_cheat_caller_address(bridge.contract_address, USER());
        bridge.bridge_to_l1(L1_RECIPIENT(), 0_u256);
    }
}
