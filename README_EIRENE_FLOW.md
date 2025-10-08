## Eirene MVP: Volume-Based Ledger and Atomic MEV Finalization

### Components

- **EireneHook (`src/EireneHook.sol`)**: Uniswap v4 hook that logs each swap and records normalized volume to the `BlockManager`.
- **BlockManager (`src/BlockManager.sol`)**: Maintains cumulative normalized volume (CNV), emits `BlockCandidate` when thresholds are crossed, and finalizes blocks while atomically forwarding MEV to the treasury.
- **MEVTreasury (`src/MEVTreasury.sol`)**: Receives realized MEV (ETH), emits `Deposited`, and exposes `balance()` for distribution scripts.

### Data Model and Events

- Header: `{ height, prevHash, merkleRoot, cnv, timestamp, relayer, cid, mevRealized }`
- Events:
  - `TradeLogged(poolId, tradeSeq, trader, tokenIn, tokenOut, amountIn, amountOut, normalizedVolume, payloadCid)`
  - `TradeRecorded(poolId, normalizedVolume, payloadCid, newCnv)`
  - `BlockCandidate(nextHeight, cnv)`
  - `BlockFinalized(height, headerHash, merkleRoot, cnv, relayer, mevRealized)`
  - `Deposited(from, amount)`

### Flow

1) Swap occurs on Uniswap v4 pool with `EireneHook` enabled.
   - `afterSwap` fires, computing a simple normalized volume (MVP uses `abs(amountSpecified)`).
   - `EireneHook` emits `TradeLogged` and calls `BlockManager.recordTrade(poolId, normalizedVolume, payloadCid)`.

2) `BlockManager.recordTrade` updates CNV and checks block threshold.
   - If `CNV >= (height + 1) * VPB`, emit `BlockCandidate(nextHeight, CNV)`.

3) Off-chain relayer/indexer sees the `BlockCandidate` and builds a batch.
   - Collects swaps, computes internal netting and optimal on-chain arbitrage.
   - Prepares `merkleRoot`, `cid` (off-chain payload), and calculates `mevRealized` to be transferred.

4) Relayer performs atomic finalization.
   - Executes the on-chain settlement/arbitrage in the same transaction.
   - Calls `BlockManager.finalizeBlock{value: mevRealized}(merkleRoot, cid, cnvSnapshot, mevRealized)`.
   - ETH is forwarded to `MEVTreasury` in-call; on success, header is stored and `BlockFinalized` emitted.

5) Distribution scripts read headers and `MEVTreasury.balance()`.
   - Governance logic splits MEV among LPs, optional trader rebates, relayer fees, and reserve.

### Parameters

- `VPB` (Volume Per Block): block threshold in normalized units.
- `minTradeVolume`: spam guard; small trades below this are rejected by the hook.

### Scripts

- `script/00_DeployEirene.s.sol` deploys the stack (Treasury, BlockManager, Hook with mined flags).
  - Env overrides: `EIRENE_VPB` and `EIRENE_MIN_TRADE`.
- `script/03_Swap.s.sol` performs a sample swap.
  - Reads `EIRENE_BLOCK_MANAGER` to optionally log `CNV` after swap.

### Tests

- `test/BlockManager.t.sol`:
  - `test_RecordTradeEmitsCandidateAtThreshold`: verifies CNV growth and `BlockCandidate` emission.
  - `test_FinalizeBlock_TransfersETHAndStoresHeader`: exercises `finalizeBlock` and checks Treasury balance and header storage.
- `test/EireneHook.t.sol`:
  - Validates `afterSwap` causes CNV increments via a test-only wrapper.

### Building and Testing

```bash
forge build
forge test
```

### Deploy

```bash
# optional parameterization
export EIRENE_VPB=1000000000000000000
export EIRENE_MIN_TRADE=1000000000000000

forge script script/00_DeployEirene.s.sol:DeployEireneScript \
  --rpc-url $RPC_URL --private-key $PK --broadcast
```

### Demo Swap

```bash
# Optionally set manager to log CNV after the swap
export EIRENE_BLOCK_MANAGER=0xYourBlockManager

forge script script/03_Swap.s.sol:SwapScript \
  --rpc-url $RPC_URL --private-key $PK --broadcast
```

### Notes and Next Steps

- MVP normalization uses `abs(amountSpecified)`; replace with robust TWAP/decimal normalization per pool.
- Add challenge windows, bonds, and slashing in `BlockManager` for omitted/invalid batches.
- Extend `MEVTreasury` with distribution logic and role-guarded withdrawals.
- Persist batch payloads to IPFS/Arweave and include CID in headers.


