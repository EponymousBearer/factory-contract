// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title SimpleWallet (child contract)
/// @notice Factory isi contract ki copies banati hai. Har wallet ka apna owner aur naam hai.
contract SimpleWallet {
    address public immutable owner; // wallet ka malik (factory nahi, balki jis ne factory ko call kiya)
    address public immutable factory; // kis factory ne banaya
    string public name; // wallet ka naam, misaal "Ali ki bachat"

    error NotOwner(address caller);
    error TransferFailed();

    event Deposited(address indexed from, uint256 amount);
    event Withdrawn(address indexed to, uint256 amount);

    /// @dev Constructor deploy ke waqt sirf ek dafa chalta hai. Yahan msg.sender = factory hota hai.
    constructor(address _owner, string memory _name) {
        owner = _owner;
        factory = msg.sender;
        name = _name;
    }

    /// @notice Koi bhi wallet mein ETH daal sakta hai
    receive() external payable {
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Sirf owner ETH nikal sakta hai
    function withdraw(uint256 amount) external {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        emit Withdrawn(owner, amount);
        (bool ok,) = owner.call{value: amount}("");
        if (!ok) revert TransferFailed();
    }

    function balance() external view returns (uint256) {
        return address(this).balance;
    }
}
