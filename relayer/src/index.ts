import 'dotenv/config';
import { JsonRpcProvider, Wallet, Interface, Log, parseEther } from 'ethers';

// Minimal ABI fragments
const BLOCK_MANAGER_ABI = [
  'event BlockCandidate(uint256 indexed nextHeight, uint256 cnv)',
  'event BlockFinalized(uint256 indexed height, bytes32 headerHash, bytes32 merkleRoot, uint256 cnv, address relayer, uint256 mevRealized)',
  'function cumulativeNormalizedVolume() view returns (uint256)',
  'function height() view returns (uint256)',
  'function finalizeBlock(bytes32 merkleRoot, bytes32 cid, uint256 cnvSnapshot, uint256 mevRealized) payable'
];

type Cfg = {
  rpcUrl: string;
  pk: string;
  blockManager: string;
  mevEth: string; // e.g. '0.001'
  merkleRoot?: string; // demo constant
  cid?: string; // demo constant
};

function getCfg(): Cfg {
  const rpcUrl = process.env.RPC || '';
  const pk = process.env.PK || '';
  const blockManager = process.env.EIRENE_BLOCK_MANAGER || '';
  const mevEth = process.env.MEV_ETH || '0.001';
  const merkleRoot = process.env.MERKLE_ROOT || '0xd6c66cad06fe14fdb6ce9297d80d32f24d7428996d0045cbf90cc345c677ba16';
  const cid = process.env.PAYLOAD_CID || '0x3a1574ce2d4c00bd02663ec53434234f93e3c314479d765bb3ef74f3b30fabbd';
  if (!rpcUrl || !pk || !blockManager) {
    throw new Error('Missing RPC, PK, or EIRENE_BLOCK_MANAGER env');
  }
  return { rpcUrl, pk, blockManager, mevEth, merkleRoot, cid };
}

async function main() {
  const cfg = getCfg();
  const provider = new JsonRpcProvider(cfg.rpcUrl);
  const wallet = new Wallet(cfg.pk, provider);
  const iface = new Interface(BLOCK_MANAGER_ABI);

  console.log('Relayer started', { chainId: await provider.getNetwork().then(n => Number(n.chainId)), bm: cfg.blockManager, relayer: wallet.address });

  const topicBlockCandidate = (iface as any).getEventTopic
    ? (iface as any).getEventTopic('BlockCandidate')
    : (iface.getEvent('BlockCandidate') as any).topicHash;

  // Some RPCs block filter/subscription methods on free tier; use polling getLogs
  let lastScanned = await provider.getBlockNumber();
  console.log('Watching for BlockCandidate events (polling)... fromBlock=', lastScanned + 1);
  setInterval(async () => {
    try {
      const current = await provider.getBlockNumber();
      if (current < lastScanned + 1) return;
      const logs = await provider.getLogs({
        address: cfg.blockManager,
        topics: [topicBlockCandidate],
        fromBlock: lastScanned + 1,
        toBlock: current
      });
      for (const log of logs) {
        try {
          const parsed = iface.parseLog({ data: log.data, topics: [...log.topics] });
          const nextHeight = parsed?.args[0] as bigint;
          const cnv = parsed?.args[1] as bigint;
          console.log(`[BlockCandidate] nextHeight=${nextHeight} cnv=${cnv} @block=${log.blockNumber}`);

          // Demo finalize with configured MEV_ETH
          const mevWei = parseEther(cfg.mevEth);
          const tx = await wallet.sendTransaction({
            to: cfg.blockManager,
            value: mevWei,
            data: iface.encodeFunctionData('finalizeBlock', [cfg.merkleRoot, cfg.cid, cnv, mevWei])
          });
          console.log('finalizeBlock sent', tx.hash);
          const receipt = await tx.wait();
          console.log('finalizeBlock confirmed in', receipt?.blockNumber);
        } catch (e: any) {
          console.error('Relayer error per-log:', e?.shortMessage || e?.message || e);
        }
      }
      lastScanned = current;
    } catch (e: any) {
      console.error('@POLL Error:', e?.shortMessage || e?.message || e);
    }
  }, 5000);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});


