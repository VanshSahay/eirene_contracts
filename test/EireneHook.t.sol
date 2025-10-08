// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {ModifyLiquidityParams, SwapParams} from "@uniswap/v4-core/src/types/PoolOperation.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";
import {BalanceDelta, BalanceDeltaLibrary} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {HookMiner} from "@uniswap/v4-periphery/src/utils/HookMiner.sol";

import {MEVTreasury} from "../src/MEVTreasury.sol";
import {BlockManager} from "../src/BlockManager.sol";
import {EireneHook} from "../src/EireneHook.sol";

contract TestableEireneHook is EireneHook {
    constructor(IPoolManager _poolManager, BlockManager _bm, uint256 _min)
        EireneHook(_poolManager, _bm, _min)
    {}

    function simulateAfterSwap(address sender, PoolKey calldata key, SwapParams calldata params, bytes calldata data)
        external
        returns (bytes4, int128)
    {
        return _afterSwap(sender, key, params, BalanceDeltaLibrary.ZERO_DELTA, data);
    }
}

contract EireneHookTest is Test {
    MEVTreasury treasury;
    BlockManager bm;
    TestableEireneHook hook;

    function setUp() public {
        treasury = new MEVTreasury();
        bm = new BlockManager(treasury, 100);
        uint160 flags = uint160(Hooks.BEFORE_SWAP_FLAG | Hooks.AFTER_SWAP_FLAG);
        bytes memory constructorArgs = abi.encode(IPoolManager(address(1)), bm, uint256(1));
        (address expected, bytes32 salt) = HookMiner.find(address(this), flags, type(TestableEireneHook).creationCode, constructorArgs);
        hook = new TestableEireneHook{salt: salt}(IPoolManager(address(1)), bm, 1);
        assertEq(address(hook), expected);
    }

    function test_AfterSwap_RecordsTradeAndEmits() public {
        PoolKey memory key = PoolKey({
            currency0: Currency.wrap(address(0x1)),
            currency1: Currency.wrap(address(0x2)),
            fee: 3000,
            tickSpacing: 60,
            hooks: hook
        });

        SwapParams memory params = SwapParams({
            zeroForOne: true,
            amountSpecified: -int256(5),
            sqrtPriceLimitX96: 0
        });

        // Expect BlockManager TradeRecorded via recording, so watch CNV growth
        uint256 beforeCnv = bm.cumulativeNormalizedVolume();
        (bytes4 sel, int128 delta) = hook.simulateAfterSwap(address(this), key, params, bytes(""));
        assertEq(sel, hook.afterSwap.selector);
        assertEq(delta, 0);
        assertEq(bm.cumulativeNormalizedVolume(), beforeCnv + 5);
    }
}


