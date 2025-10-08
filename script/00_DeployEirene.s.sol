// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";

import {BaseScript} from "./base/BaseScript.sol";

import {MEVTreasury} from "../src/MEVTreasury.sol";
import {BlockManager} from "../src/BlockManager.sol";
import {EireneHook} from "../src/EireneHook.sol";

/// @notice Deploys MEVTreasury, BlockManager (VPB), and EireneHook (minTradeVolume) with mined flags
contract DeployEireneScript is BaseScript {
    // Defaults can be overridden via env: EIRENE_VPB and EIRENE_MIN_TRADE
    uint256 public constant DEFAULT_VPB = 1e18; // one 1e18 normalized volume per block
    uint256 public constant DEFAULT_MIN_TRADE = 1e15; // dust guard

    function run() external {
        // Flags: beforeSwap + afterSwap
        uint160 flags = uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG);

        // Resolve params from env or fall back to defaults
        uint256 vpb = vm.envOr("EIRENE_VPB", DEFAULT_VPB);
        uint256 minTrade = vm.envOr("EIRENE_MIN_TRADE", DEFAULT_MIN_TRADE);

        // Deploy Treasury and BlockManager
        vm.startBroadcast();
        MEVTreasury treasury = new MEVTreasury();
        BlockManager blockManager = new BlockManager(treasury, vpb);
        vm.stopBroadcast();

        // Mine salt for EireneHook
        bytes memory constructorArgs = abi.encode(poolManager, blockManager, minTrade);
        (address hookAddress, bytes32 salt) =
            HookMiner.find(CREATE2_FACTORY, flags, type(EireneHook).creationCode, constructorArgs);

        // Deploy Hook with mined salt
        vm.startBroadcast();
        EireneHook hook = new EireneHook{salt: salt}(poolManager, blockManager, minTrade);
        vm.stopBroadcast();

        require(address(hook) == hookAddress, "DeployEirene: Hook Address Mismatch");

        // Labels for readability
        vm.label(address(treasury), "MEVTreasury");
        vm.label(address(blockManager), "BlockManager");
        vm.label(address(hook), "EireneHook");
    }
}


