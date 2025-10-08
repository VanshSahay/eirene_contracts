// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";

import {BaseScript} from "./base/BaseScript.sol";
import {BlockManager} from "../src/BlockManager.sol";
import {console2} from "forge-std/console2.sol";

contract SwapScript is BaseScript {
    // Optionally set these via env or update `BaseScript.hookContract`
    BlockManager public blockManager = BlockManager(vm.envOr("EIRENE_BLOCK_MANAGER", address(0)));

    function run() external {
        PoolKey memory poolKey = PoolKey({
            currency0: currency0,
            currency1: currency1,
            fee: 3000,
            tickSpacing: 60,
            hooks: hookContract // This must match the pool
        });
        bytes memory hookData = new bytes(0);

        vm.startBroadcast();

        // We'll approve both, just for testing.
        token1.approve(address(swapRouter), type(uint256).max);
        token0.approve(address(swapRouter), type(uint256).max);

        // Execute swap
        swapRouter.swapExactTokensForTokens({
            amountIn: 1e18,
            amountOutMin: 0, // Very bad, but we want to allow for unlimited price impact
            zeroForOne: true,
            poolKey: poolKey,
            hookData: hookData,
            receiver: deployerAddress,
            deadline: block.timestamp + 30
        });

        // If `EIRENE_BLOCK_MANAGER` is provided, log CNV to observe growth and watch for BlockCandidate in tx logs
        if (address(blockManager) != address(0)) {
            uint256 cnv = blockManager.cumulativeNormalizedVolume();
            console2.log("CNV:", cnv);
        }

        vm.stopBroadcast();
    }
}
