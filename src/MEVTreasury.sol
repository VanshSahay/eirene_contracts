// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

/// @title MEVTreasury
/// @notice Receives realized MEV and tracks balances for distribution.
contract MEVTreasury {
    event Deposited(address indexed from, uint256 amount);

    /// @notice Accept plain ETH transfers and emit a deposit event.
    receive() external payable {
        require(msg.value > 0, "NO_VALUE");
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Accept ETH deposits. Used by relayers during atomic finalize.
    function deposit() external payable {
        require(msg.value > 0, "NO_VALUE");
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Current ETH balance held by the treasury.
    function balance() external view returns (uint256) {
        return address(this).balance;
    }
}


