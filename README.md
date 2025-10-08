# Eirene: Volume-Based Ledger with Atomic MEV Finalization

## TL;DR

Eirene is a logical, verifiable ledger whose height advances when cumulative on-chain trading volume crosses predefined thresholds. Trades captured by Uniswap v4 hooks are batched into volume blocks. Permissionless relayers finalize blocks after atomically capturing and depositing realized MEV into an on-chain MEV Treasury. MEV flows primarily to LPs (and optionally traders); relayers earn predictable fees and post bonds to deter fraud. This converts dispersed MEV into transparent, redistributable protocol revenue and reduces sandwiching/private-mempool capture.

## Motivation

- **Problem**: MEV is largely captured by private actors (sandwiching, frontrunning), leaking value from LPs/traders.
- **Observation**: Most MEV stems from on-chain swaps; coordinating around realized volume enables capture and redistribution.
- **Goal**: A permissionless system that (1) realizes swap MEV on-chain to a treasury, (2) redistributes to LPs (and optionally traders), and (3) improves trader protection from reordering attacks.

## Core Idea

- **VPB (Volume Per Block)**: normalized trading volume per logical “volume block”.
- Each swap via a Uniswap v4 hook contributes to **CNV (Cumulative Normalized Volume)**.
- When `CNV ≥ (height + 1) * VPB`, a `BlockCandidate` is emitted.
- A permissionless relayer atomically captures MEV, transfers profit to the treasury, and calls `finalizeBlock(merkleRoot, cid, cnvSnapshot, mevRealized)`.
- On-chain stores compact headers; full batch data lives off-chain (IPFS/Arweave) via `cid`.

## What It Solves

- **MEV → Protocol revenue**: capture in canonical finalization; route to treasury for LP/trader benefit.
- **Reduce sandwich/private mempools**: atomic settlement and internal netting shrink exploitable windows.
- **Canonical trade tape**: Merkle-rooted batches enable verifiable inclusion proofs.
- **Economic time**: chain height reflects real activity (volume), not wall clock.
- **New primitives**: volume-based derivatives/expiries; MEV-linked LP rewards.

## Architecture

- **Hook (`src/EireneHook.sol`)**: after each swap, emits `TradeLogged` and calls `BlockManager.recordTrade(poolId, normalizedVolume, payloadCid)`.
- **BlockManager (`src/BlockManager.sol`)**:
  - Tracks `cumulativeNormalizedVolume`, `volumePerBlock`, `height`, `lastHeaderHash`.
  - Emits `BlockCandidate(nextHeight, cnv)` when thresholds cross.
  - `finalizeBlock(...)` forwards ETH to the treasury atomically and stores a compact `Header`.
- **MEVTreasury (`src/MEVTreasury.sol`)**: receives ETH via `receive()`/`deposit()`, emits `Deposited`, exposes `balance()` for distribution.

Events and header:
- `TradeLogged(bytes32 poolId, uint256 tradeSeq, address trader, address tokenIn, address tokenOut, uint256 amountIn, uint256 amountOut, uint256 normalizedVolume, bytes32 payloadCid)`
- `TradeRecorded(bytes32 poolId, uint256 normalizedVolume, bytes32 payloadCid, uint256 newCnv)`
- `BlockCandidate(uint256 nextHeight, uint256 cnv)`
- `BlockFinalized(uint256 height, bytes32 headerHash, bytes32 merkleRoot, uint256 cnv, address relayer, uint256 mevRealized)`
- `Header { uint256 height; bytes32 prevHash; bytes32 merkleRoot; uint256 cnv; uint256 timestamp; address relayer; bytes32 cid; uint256 mevRealized; }`

## MEV Capture

- Recommended: **atomic capture**. The relayer executes arb/settlement and calls `finalizeBlock()` in the same transaction, sending ETH to the treasury. No reliance on off-chain reporting; funds are in-tx and safe from frontrunning.

## Incentives & Parameters (example, tunable)

- **VPB**: target ~500–2000 trades per block.
- **Relayer fee**: gas reimbursement + 5% of `mevRealized`.
- **MEV allocation**: 90% LP pool, 5% relayer fee, 5% protocol reserve.
- **Relayer bond**: 10–100× expected payout.
- **Min trade volume**: ≥ 0.01 VPB to prevent dust spam.

## Security Considerations

- **Wash/spam**: minTradeVolume, TWAP normalization, cyclic self-trade filters, fee economics.
- **Relayer fraud**: atomic transfer and merkle inclusion; bonding and slashing extensions.
- **Frontrunning**: profit is transferred before/simultaneous with finalization.
- **Oracle manipulation**: use TWAP from pool reserves over windows.
- **Omission**: challenge windows and proofs enable detection and slashing (future work).

## Repo Layout

- Contracts: `src/MEVTreasury.sol`, `src/BlockManager.sol`, `src/EireneHook.sol`, `src/MockToken.sol`
- Scripts:
  - `script/00_DeployEirene.s.sol` (deploy treasury + manager + hook; env: `EIRENE_VPB`, `EIRENE_MIN_TRADE`)
  - `script/00_DeployTokens.s.sol` (deploy demo ERC20s)
  - `script/01_CreatePoolAndAddLiquidity.s.sol` (init pool + add liquidity)
  - `script/03_Swap.s.sol` (perform swap; logs CNV if `EIRENE_BLOCK_MANAGER` set)
- Tests: `test/BlockManager.t.sol`, `test/EireneHook.t.sol`
- Flow doc: `README_EIRENE_FLOW.md`

## Quickstart

Install and test:

```bash
forge install
forge build
forge test
```

### Deploy core (example: Unichain Sepolia)

```bash
export RPC=https://unichain-sepolia.drpc.org
export PK=<PRIVATE_KEY>

# Optional params
export EIRENE_VPB=1000000000000000000       # 1e18
export EIRENE_MIN_TRADE=1000000000000000    # 1e15

forge script script/00_DeployEirene.s.sol:DeployEireneScript \
  --rpc-url $RPC --private-key $PK --broadcast
```

Output artifacts include deployed addresses for `MEVTreasury`, `BlockManager`, and `EireneHook` in `broadcast/.../run-latest.json`.

### Demo tokens (optional)

```bash
forge script script/00_DeployTokens.s.sol:DeployTokens \
  --rpc-url $RPC --private-key $PK --broadcast
```

Set env for scripts:

```bash
export EIRENE_TOKEN0=<Token0>
export EIRENE_TOKEN1=<Token1>
export EIRENE_HOOK_ADDRESS=<EireneHook>
export EIRENE_BLOCK_MANAGER=<BlockManager>
```

### Create pool and add liquidity

```bash
forge script script/01_CreatePoolAndAddLiquidity.s.sol:CreatePoolAndAddLiquidityScript \
  --rpc-url $RPC --private-key $PK --broadcast
```

### Swap (grows CNV)

```bash
forge script script/03_Swap.s.sol:SwapScript \
  --rpc-url $RPC --private-key $PK --broadcast
```

### Finalize a block (relayer path)

```bash
cast send <BlockManager> \
  "finalizeBlock(bytes32,bytes32,uint256,uint256)" \
  <merkleRoot> <cid> <cnvSnapshot> <mevWei> \
  --value <mevWei> --rpc-url $RPC --private-key $PK
```

Verify state:

```bash
cast call <BlockManager> "cumulativeNormalizedVolume()(uint256)" --rpc-url $RPC
cast call <BlockManager> "height()(uint256)" --rpc-url $RPC
cast call <MEVTreasury> "balance()(uint256)" --rpc-url $RPC
```

## Roadmap

1) MVP on single high-volume pool to simplify normalization.
2) Harden normalization (TWAP/decimals), add spam defenses.
3) Add relayer bonds, challenge windows, and slashing.
4) Distribution scripts for LPs/traders per governance policy.
5) Expanded testing/adversarial scenarios.

## Deployed (example)

- MEVTreasury: `0x1163f08adb28761910f54e386ec2fe1ca2a9d447`
- BlockManager: `0x1c293679e33a23a0a423b3e5d7948ac06cef1612`
- EireneHook: `0x741810d385ae8bfc93fa42614bc56d9ce6ca80c0`
- Demo tokens: `Token0=0x5f206f5a3c9e21698879d9226bcce790f62d7cf8`, `Token1=0x39da16b86f15d35839434c496d7ca6669e132973`
