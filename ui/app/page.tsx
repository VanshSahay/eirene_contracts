"use client";
import { useEffect, useMemo, useState } from 'react';
import { Interface, JsonRpcProvider, Wallet, formatEther, parseEther } from 'ethers';

const BLOCK_MANAGER_ABI = [
  'event BlockCandidate(uint256 indexed nextHeight, uint256 cnv)',
  'event BlockFinalized(uint256 indexed height, bytes32 headerHash, bytes32 merkleRoot, uint256 cnv, address relayer, uint256 mevRealized)',
  'function cumulativeNormalizedVolume() view returns (uint256)',
  'function height() view returns (uint256)',
  'function finalizeBlock(bytes32 merkleRoot, bytes32 cid, uint256 cnvSnapshot, uint256 mevRealized) payable'
];

const EIRENE = {
  RPC: process.env.NEXT_PUBLIC_RPC || 'https://unichain-sepolia.drpc.org',
  BLOCK_MANAGER: process.env.NEXT_PUBLIC_BLOCK_MANAGER || '',
  TREASURY: process.env.NEXT_PUBLIC_TREASURY || '',
  PK: process.env.NEXT_PUBLIC_PK || '',
  TOKEN0: process.env.NEXT_PUBLIC_TOKEN0 || '',
  TOKEN1: process.env.NEXT_PUBLIC_TOKEN1 || '',
  HOOK: process.env.NEXT_PUBLIC_HOOK || '',
  ROUTER: process.env.NEXT_PUBLIC_ROUTER || '0x9cD2b0a732dd5e023a5539921e0FD1c30E198Dba',
  FEE: Number(process.env.NEXT_PUBLIC_FEE || '3000'),
  TICK_SPACING: Number(process.env.NEXT_PUBLIC_TICK_SPACING || '60')
};

export default function Page() {
  const [cnv, setCnv] = useState<string>('0');
  const [height, setHeight] = useState<string>('0');
  const [status, setStatus] = useState<string>('');
  const [mevEth, setMevEth] = useState<string>('0.001');
  const [amountIn, setAmountIn] = useState<string>('1');
  const [zeroForOne, setZeroForOne] = useState<boolean>(true);

  const provider = useMemo(() => new JsonRpcProvider(EIRENE.RPC), []);
  const wallet = useMemo(() => (EIRENE.PK ? new Wallet(EIRENE.PK, provider) : null), [provider]);
  const iface = useMemo(() => new Interface(BLOCK_MANAGER_ABI), []);

  async function refresh() {
    if (!EIRENE.BLOCK_MANAGER) return;
    const dataCnv = await provider.call({ to: EIRENE.BLOCK_MANAGER, data: iface.encodeFunctionData('cumulativeNormalizedVolume', []) });
    const dataH = await provider.call({ to: EIRENE.BLOCK_MANAGER, data: iface.encodeFunctionData('height', []) });
    setCnv(BigInt(dataCnv).toString());
    setHeight(BigInt(dataH).toString());
  }

  async function finalizeNow() {
    if (!wallet) { setStatus('No PK configured'); return; }
    const cnvSnapshot = BigInt(await provider.call({ to: EIRENE.BLOCK_MANAGER, data: iface.encodeFunctionData('cumulativeNormalizedVolume', []) }));
    const mevWei = parseEther(mevEth);
    setStatus('Sending finalizeBlock...');
    const tx = await wallet.sendTransaction({
      to: EIRENE.BLOCK_MANAGER,
      value: mevWei,
      data: iface.encodeFunctionData('finalizeBlock', [
        '0xd6c66cad06fe14fdb6ce9297d80d32f24d7428996d0045cbf90cc345c677ba16',
        '0x3a1574ce2d4c00bd02663ec53434234f93e3c314479d765bb3ef74f3b30fabbd',
        cnvSnapshot,
        mevWei
      ])
    });
    setStatus(`Tx: ${tx.hash}`);
    const rc = await tx.wait();
    setStatus(`Confirmed in ${rc?.blockNumber}`);
    await refresh();
  }

  useEffect(() => { refresh(); }, []);

  return (
    <main className="max-w-3xl mx-auto py-10 px-4 space-y-6">
      <h1 className="text-2xl font-semibold">Eirene Dashboard</h1>
      <div className="grid grid-cols-2 gap-4">
        <div className="rounded-lg border border-neutral-800 p-4">
          <div className="text-neutral-400 text-sm">CNV</div>
          <div className="text-xl font-mono">{cnv}</div>
        </div>
        <div className="rounded-lg border border-neutral-800 p-4">
          <div className="text-neutral-400 text-sm">Height</div>
          <div className="text-xl font-mono">{height}</div>
        </div>
      </div>

      <div className="rounded-lg border border-neutral-800 p-4 space-y-3">
        <div className="text-neutral-400 text-sm">Finalize (demo)</div>
        <div className="flex items-center gap-2">
          <input className="bg-neutral-900 border border-neutral-800 rounded px-3 py-2 w-40" value={mevEth} onChange={e=>setMevEth(e.target.value)} />
          <button onClick={finalizeNow} className="bg-white text-black rounded px-4 py-2">Finalize</button>
          <button onClick={refresh} className="border border-neutral-700 rounded px-4 py-2">Refresh</button>
        </div>
        {status && <div className="text-sm text-neutral-300">{status}</div>}
      </div>

      <SwapPanel provider={provider} wallet={wallet} setStatus={setStatus} />

      <div className="text-xs text-neutral-500">
        Using PK: {wallet?.address || 'Not configured'}
      </div>
    </main>
  );
}

function SwapPanel({ provider, wallet, setStatus }: { provider: JsonRpcProvider; wallet: Wallet | null; setStatus: (s: string)=>void; }) {
  const [amountIn, setAmountIn] = useState<string>('1');
  const [zeroForOne, setZeroForOne] = useState<boolean>(true);
  const ifaceRouter = useMemo(() => new Interface([
    'function swapExactTokensForTokens(uint256 amountIn, uint256 amountOutMin, bool zeroForOne, (address currency0, address currency1, uint24 fee, int24 tickSpacing, address hooks) poolKey, bytes hookData, address receiver, uint256 deadline) returns (int256)'
  ]), []);
  const ifaceErc20 = useMemo(() => new Interface([
    'function approve(address spender, uint256 amount) returns (bool)'
  ]), []);

  async function doSwap() {
    if (!wallet) { setStatus('No PK configured'); return; }
    if (!EIRENE.TOKEN0 || !EIRENE.TOKEN1 || !EIRENE.HOOK) { setStatus('Missing token or hook env'); return; }
    const t0 = EIRENE.TOKEN0.toLowerCase();
    const t1 = EIRENE.TOKEN1.toLowerCase();
    const hookAddr = EIRENE.HOOK.toLowerCase();
    const [c0, c1] = (BigInt(t0) < BigInt(t1)) ? [t0, t1] : [t1, t0];
    const poolKey = [c0, c1, EIRENE.FEE, EIRENE.TICK_SPACING, hookAddr];
    const amt = parseEther(amountIn);

    const tokenIn = zeroForOne ? (c0 === t0 ? EIRENE.TOKEN0 : EIRENE.TOKEN1) : (c0 === t0 ? EIRENE.TOKEN1 : EIRENE.TOKEN0);

    // approve
    setStatus('Approving...');
    const approveTx = await wallet.sendTransaction({ to: tokenIn, data: ifaceErc20.encodeFunctionData('approve', [EIRENE.ROUTER, amt]) });
    await approveTx.wait();

    setStatus('Swapping...');
    const deadline = BigInt(Math.floor(Date.now()/1000) + 120);
    const swapTx = await wallet.sendTransaction({
      to: EIRENE.ROUTER,
      data: ifaceRouter.encodeFunctionData('swapExactTokensForTokens', [amt, 0n, zeroForOne, poolKey, '0x', wallet.address, deadline])
    });
    const rc = await swapTx.wait();
    setStatus(`Swap confirmed in ${rc?.blockNumber}`);
  }

  return (
    <div className="rounded-lg border border-neutral-800 p-4 space-y-3">
      <div className="text-neutral-400 text-sm">Swap (demo)</div>
      <div className="flex items-center gap-2">
        <input className="bg-neutral-900 border border-neutral-800 rounded px-3 py-2 w-40" value={amountIn} onChange={e=>setAmountIn(e.target.value)} />
        <label className="flex items-center gap-2 text-sm">
          <input type="checkbox" checked={zeroForOne} onChange={e=>setZeroForOne(e.target.checked)} /> zeroForOne
        </label>
        <button onClick={doSwap} className="bg-white text-black rounded px-4 py-2">Swap</button>
      </div>
      <div className="text-xs text-neutral-500">Router: {EIRENE.ROUTER}</div>
    </div>
  );
}


