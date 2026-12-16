// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {SimpleWallet} from "./SimpleWallet.sol";

/// @title WalletFactory
/// @notice Ek contract jo dusre contracts (SimpleWallet) deploy karta hai. 2 tareeqe:
///         1. CREATE  (`new`)            -> address factory ke nonce pe depend karta hai
///         2. CREATE2 (`new {salt: ..}`) -> address pehle se predict ho sakta hai
contract WalletFactory {
    SimpleWallet[] public wallets; // har banaya hua wallet yahan record hota hai
    mapping(address => address[]) public walletsOf; // owner => us ke wallets

    event WalletCreated(address indexed wallet, address indexed owner, string name, bool usedCreate2, bytes32 salt);

    // =========================================================
    //                   1. CREATE (normal new)
    // =========================================================

    /// @notice Naya wallet banao. Address = keccak256(rlp(factory, nonce)) se banta hai.
    function createWallet(string calldata name) external returns (address) {
        SimpleWallet wallet = new SimpleWallet(msg.sender, name); // `new` = CREATE opcode
        _record(wallet, false, bytes32(0));
        return address(wallet);
    }

    // =========================================================
    //                   2. CREATE2 (salt ke saath)
    // =========================================================

    /// @notice Salt ke saath wallet banao. Same salt + same args dobara use ho to revert.
    function createWalletWithSalt(string calldata name, bytes32 salt) external returns (address) {
        SimpleWallet wallet = new SimpleWallet{salt: salt}(msg.sender, name); // = CREATE2 opcode
        _record(wallet, true, salt);
        return address(wallet);
    }

    /// @notice Deploy se PEHLE bata do ke CREATE2 wallet kis address pe banega.
    /// @dev Formula: address = last 20 bytes of keccak256(0xff ++ factory ++ salt ++ keccak256(initCode))
    function predictAddress(bytes32 salt, address owner, string calldata name) public view returns (address) {
        // initCode = contract ka creationCode + constructor arguments (ABI-encoded)
        bytes memory initCode = abi.encodePacked(type(SimpleWallet).creationCode, abi.encode(owner, name));

        bytes32 hash = keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, keccak256(initCode)));

        // bytes32 (32 byte) -> uint256 -> uint160 (aakhri 20 byte) -> address
        return address(uint160(uint256(hash)));
    }

    // =========================================================
    //                       Read functions
    // =========================================================

    function getWallets() external view returns (SimpleWallet[] memory) {
        return wallets;
    }

    function getWalletCount() external view returns (uint256) {
        return wallets.length;
    }

    function getWalletsOf(address owner) external view returns (address[] memory) {
        return walletsOf[owner];
    }

    // =========================================================
    //                         Internal
    // =========================================================

    /// @dev Dono create functions ka common kaam: array mein daalo aur event emit karo
    function _record(SimpleWallet wallet, bool usedCreate2, bytes32 salt) internal {
        wallets.push(wallet);
        walletsOf[msg.sender].push(address(wallet));
        emit WalletCreated(address(wallet), msg.sender, wallet.name(), usedCreate2, salt);
    }
}
