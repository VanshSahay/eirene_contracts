## Eirene Relayer (Demo)

Minimal TypeScript relayer that listens for `BlockCandidate` events and finalizes blocks by atomically forwarding ETH to `MEVTreasury` via `BlockManager.finalizeBlock`.

### Setup

```bash
cd relayer
pnpm i || npm i || yarn
cp .env.example .env  # then edit values
```

Required env:

- `RPC`: RPC URL (e.g., Unichain Sepolia)
- `PK`: relayer private key
- `EIRENE_BLOCK_MANAGER`: deployed BlockManager address
- `MEV_ETH`: demo ETH amount to forward (e.g. 0.001)
- `MERKLE_ROOT`: demo merkle root
- `PAYLOAD_CID`: demo CID

### Run

```bash
npm run start
```

On `BlockCandidate`, it will submit `finalizeBlock(merkleRoot, cid, cnvSnapshot, mevRealized)` with `msg.value == mevRealized`.

NOTE: This is a demo; production relayer must build the batch, compute exact `mevRealized`, and implement safety (bonds, retries, monitoring).


