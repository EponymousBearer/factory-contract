// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {WalletFactory} from "../src/WalletFactory.sol";
import {SimpleWallet} from "../src/SimpleWallet.sol";

contract WalletFactoryTest is Test {
    WalletFactory factory;
    address ali = makeAddr("ali");
    address sara = makeAddr("sara");

    event WalletCreated(address indexed wallet, address indexed owner, string name, bool usedCreate2, bytes32 salt);

    function setUp() public {
        factory = new WalletFactory();
    }

    // =========================================================
    //                    CREATE (new)
    // =========================================================

    function test_CreateWallet_DeploysChildWithCorrectData() public {
        vm.prank(ali);
        address addr = factory.createWallet("Ali ki bachat");
        SimpleWallet w = SimpleWallet(payable(addr));

        assertTrue(addr.code.length > 0, "child has code");
        assertEq(w.owner(), ali, "owner is caller, not factory");
        assertEq(w.factory(), address(factory), "msg.sender in constructor = factory");
        assertEq(w.name(), "Ali ki bachat");
    }

    function test_CreateWallet_StoresInArrayAndCount() public {
        vm.prank(ali);
        address w1 = factory.createWallet("one");
        vm.prank(sara);
        address w2 = factory.createWallet("two");
        vm.prank(ali);
        address w3 = factory.createWallet("three");

        assertEq(factory.getWalletCount(), 3);
        SimpleWallet[] memory all = factory.getWallets();
        assertEq(address(all[0]), w1);
        assertEq(address(all[1]), w2);
        assertEq(address(factory.wallets(2)), w3);

        address[] memory alis = factory.getWalletsOf(ali);
        assertEq(alis.length, 2);
        assertEq(alis[1], w3);
    }

    function test_CreateWallet_EmitsEvent() public {
        address expected = vm.computeCreateAddress(address(factory), 1);
        vm.expectEmit(true, true, false, true);
        emit WalletCreated(expected, ali, "Ali", false, bytes32(0));
        vm.prank(ali);
        factory.createWallet("Ali");
    }

    function test_CreateAddress_DependsOnFactoryNonce() public {
        // Contract ka nonce 1 se shuru hota hai, har `new` pe +1
        address predicted1 = vm.computeCreateAddress(address(factory), 1);
        address predicted2 = vm.computeCreateAddress(address(factory), 2);

        vm.startPrank(ali);
        address w1 = factory.createWallet("a");
        address w2 = factory.createWallet("a"); // same args, phir bhi naya address
        vm.stopPrank();

        assertEq(w1, predicted1);
        assertEq(w2, predicted2);
        assertTrue(w1 != w2);
    }

    // =========================================================
    //                    CREATE2 (salt)
    // =========================================================

    function test_Create2_PredictedAddressEqualsDeployed() public {
        bytes32 salt = keccak256("my-salt");
        address predicted = factory.predictAddress(salt, ali, "Ali");
        assertEq(predicted.code.length, 0, "nothing deployed yet");

        vm.prank(ali);
        address deployed = factory.createWalletWithSalt("Ali", salt);

        assertEq(deployed, predicted);
        assertTrue(deployed.code.length > 0);
    }

    function test_Create2_MatchesFoundryComputeCreate2Address() public {
        bytes32 salt = bytes32(uint256(123));
        bytes memory initCode = abi.encodePacked(type(SimpleWallet).creationCode, abi.encode(ali, "Ali"));
        address byFoundry = vm.computeCreate2Address(salt, keccak256(initCode), address(factory));
        assertEq(factory.predictAddress(salt, ali, "Ali"), byFoundry);
    }

    function test_Create2_EmitsEventWithSalt() public {
        bytes32 salt = keccak256("s");
        address predicted = factory.predictAddress(salt, ali, "Ali");
        vm.expectEmit(true, true, false, true);
        emit WalletCreated(predicted, ali, "Ali", true, salt);
        vm.prank(ali);
        factory.createWalletWithSalt("Ali", salt);
    }

    function test_RevertWhen_SameSaltDeployedTwice() public {
        bytes32 salt = keccak256("same");
        vm.startPrank(ali);
        factory.createWalletWithSalt("Ali", salt);

        // Usi address pe pehle se contract hai -> CREATE2 fail -> revert
        vm.expectRevert();
        factory.createWalletWithSalt("Ali", salt);
        vm.stopPrank();

        assertEq(factory.getWalletCount(), 1);
    }

    function test_Create2_SameSaltDifferentArgsGivesDifferentAddress() public {
        bytes32 salt = keccak256("same");
        vm.prank(ali);
        address a = factory.createWalletWithSalt("Wallet", salt);
        vm.prank(sara); // owner alag -> initCode alag -> address alag
        address s = factory.createWalletWithSalt("Wallet", salt);
        assertTrue(a != s);
    }

    function test_Create2_DifferentFactoryGivesDifferentAddress() public {
        WalletFactory factory2 = new WalletFactory();
        bytes32 salt = keccak256("x");
        assertTrue(factory.predictAddress(salt, ali, "A") != factory2.predictAddress(salt, ali, "A"));
    }

    function testFuzz_PredictAddressMatches(bytes32 salt, address owner, string calldata name) public {
        address predicted = factory.predictAddress(salt, owner, name);
        vm.prank(owner);
        address deployed = factory.createWalletWithSalt(name, salt);
        assertEq(deployed, predicted);
        assertEq(SimpleWallet(payable(deployed)).owner(), owner);
    }

    // =========================================================
    //                 Child wallet works
    // =========================================================

    function test_ChildWallet_ReceiveAndOwnerWithdraw() public {
        vm.prank(ali);
        SimpleWallet w = SimpleWallet(payable(factory.createWallet("Ali")));

        vm.deal(sara, 2 ether);
        vm.prank(sara);
        (bool ok,) = address(w).call{value: 2 ether}("");
        assertTrue(ok);
        assertEq(w.balance(), 2 ether);

        vm.prank(ali);
        w.withdraw(1.5 ether);
        assertEq(ali.balance, 1.5 ether);
        assertEq(w.balance(), 0.5 ether);
    }

    function test_RevertWhen_NonOwnerWithdrawsFromChild() public {
        vm.prank(ali);
        SimpleWallet w = SimpleWallet(payable(factory.createWallet("Ali")));
        vm.deal(address(w), 1 ether);

        vm.prank(sara);
        vm.expectRevert(abi.encodeWithSelector(SimpleWallet.NotOwner.selector, sara));
        w.withdraw(1 ether);
    }

    function test_RevertWhen_ChildWithdrawMoreThanBalance() public {
        vm.prank(ali);
        SimpleWallet w = SimpleWallet(payable(factory.createWallet("Ali")));
        vm.prank(ali);
        vm.expectRevert(SimpleWallet.TransferFailed.selector);
        w.withdraw(1 ether);
    }
}
