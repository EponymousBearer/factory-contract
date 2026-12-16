// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {WalletFactory} from "../src/WalletFactory.sol";

// Run (local Anvil): forge script script/DeployWalletFactory.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key <anvil-key>
contract DeployWalletFactory is Script {
    function run() external returns (WalletFactory factory) {
        vm.startBroadcast();
        factory = new WalletFactory();
        vm.stopBroadcast();
        console.log("WalletFactory deployed at:", address(factory));
    }
}
