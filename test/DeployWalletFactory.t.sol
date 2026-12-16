// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {DeployWalletFactory} from "../script/DeployWalletFactory.s.sol";
import {WalletFactory} from "../src/WalletFactory.sol";

contract DeployWalletFactoryTest is Test {
    function test_DeployScript_DeploysWorkingFactory() public {
        DeployWalletFactory deployer = new DeployWalletFactory();
        WalletFactory factory = deployer.run();

        assertTrue(address(factory).code.length > 0);
        assertEq(factory.getWalletCount(), 0);

        // Deploy ke baad factory se ek wallet bana kar dekho
        factory.createWallet("first");
        assertEq(factory.getWalletCount(), 1);
    }
}
