// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Script} from "forge-std/Script.sol";
import {MockToken} from "../src/MockToken.sol";

contract DeployTokens is Script {
    function run() external {
        vm.startBroadcast();
        MockToken t0 = new MockToken("Token0", "TK0", 1_000_000e18);
        MockToken t1 = new MockToken("Token1", "TK1", 1_000_000e18);
        vm.stopBroadcast();

        vm.label(address(t0), "Token0");
        vm.label(address(t1), "Token1");
    }
}


