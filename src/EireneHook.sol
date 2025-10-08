// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {BaseHook} from "@openzeppelin/uniswap-hooks/src/base/BaseHook.sol";
import {Hooks} from "@uniswap/v4-core/src/libraries/Hooks.sol";
import {IPoolManager, SwapParams, ModifyLiquidityParams} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolKey} from "@uniswap/v4-core/src/types/PoolKey.sol";
import {PoolId, PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {Currency} from "@uniswap/v4-core/src/types/Currency.sol";
import {BalanceDelta} from "@uniswap/v4-core/src/types/BalanceDelta.sol";
import {BeforeSwapDelta, BeforeSwapDeltaLibrary} from "@uniswap/v4-core/src/types/BeforeSwapDelta.sol";

import {BlockManager} from "./BlockManager.sol";

/// @title EireneHook
/// @notice Minimal hook that logs trades and records normalized volume to the BlockManager.
contract EireneHook is BaseHook {
    using PoolIdLibrary for PoolKey;

    event TradeLogged(
        bytes32 indexed poolId,
        uint256 indexed tradeSeq,
        address trader,
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 amountOut,
        uint256 normalizedVolume,
        bytes32 payloadCid
    );

    BlockManager public immutable blockManager;
    uint256 public tradeSeq;

    // Simple normalization factor; in MVP assume 1 wei volume == 1 normalized unit
    // In production, derive from TWAP and token decimals.
    uint256 public immutable minTradeVolume; // to deter spam

    constructor(IPoolManager _poolManager, BlockManager _blockManager, uint256 _minTradeVolume)
        BaseHook(_poolManager)
    {
        require(address(_blockManager) != address(0), "BM_ZERO");
        blockManager = _blockManager;
        minTradeVolume = _minTradeVolume;
    }

    function getHookPermissions() public pure override returns (Hooks.Permissions memory) {
        return Hooks.Permissions({
            beforeInitialize: false,
            afterInitialize: false,
            beforeAddLiquidity: false,
            afterAddLiquidity: false,
            beforeRemoveLiquidity: false,
            afterRemoveLiquidity: false,
            beforeSwap: true,
            afterSwap: true,
            beforeDonate: false,
            afterDonate: false,
            beforeSwapReturnDelta: false,
            afterSwapReturnDelta: false,
            afterAddLiquidityReturnDelta: false,
            afterRemoveLiquidityReturnDelta: false
        });
    }

    function _beforeSwap(address sender, PoolKey calldata key, SwapParams calldata params, bytes calldata data)
        internal
        override
        returns (bytes4, BeforeSwapDelta, uint24)
    {
        // No change in price impact logic at beforeSwap in MVP
        return (BaseHook.beforeSwap.selector, BeforeSwapDeltaLibrary.ZERO_DELTA, 0);
    }

    function _afterSwap(address sender, PoolKey calldata key, SwapParams calldata params, BalanceDelta /*delta*/, bytes calldata /*data*/)
        internal
        override
        returns (bytes4, int128)
    {
        // Interpret delta: positive for token received by user, negative for paid
        // For MVP, use absolute of input amount as normalized volume
        uint256 normalizedVolume = _abs(params.amountSpecified);
        require(normalizedVolume >= minTradeVolume, "VOL_TOO_SMALL");

        bytes32 poolId = PoolId.unwrap(key.toId());
        address tokenIn = Currency.unwrap(key.currency0);
        address tokenOut = Currency.unwrap(key.currency1);
        uint256 amountIn = params.amountSpecified < 0 ? uint256(-params.amountSpecified) : 0;
        uint256 amountOut = params.amountSpecified > 0 ? uint256(params.amountSpecified) : 0;
        bytes32 payloadCid = bytes32(0); // placeholder; indexer populates batch off-chain

        uint256 id = ++tradeSeq;
        emit TradeLogged(poolId, id, sender, tokenIn, tokenOut, amountIn, amountOut, normalizedVolume, payloadCid);

        blockManager.recordTrade(poolId, normalizedVolume, payloadCid);
        return (BaseHook.afterSwap.selector, 0);
    }

    function _abs(int256 x) internal pure returns (uint256) {
        return uint256(x >= 0 ? x : -x);
    }
}


