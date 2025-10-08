## Eirene UI (Demo)

Minimal Next.js dashboard to:

- Display CNV and current height
- Finalize a block (demo) using a configured private key

### Setup

```bash
cd ui
npm i

export NEXT_PUBLIC_RPC=https://unichain-sepolia.drpc.org
export NEXT_PUBLIC_BLOCK_MANAGER=0x1c293679e33a23a0a423b3e5d7948ac06cef1612
export NEXT_PUBLIC_TREASURY=0x1163f08adb28761910f54e386ec2fe1ca2a9d447
export NEXT_PUBLIC_PK=0x<private-key>

npm run dev
```

Open http://localhost:3000 and use the Finalize button to send `finalizeBlock` with a chosen MEV amount.

NOTE: This demo sends transactions directly from the configured PK in the browser (not production-safe). Replace with wallet connection or backend signer for real deployments.


