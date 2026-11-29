import { useState } from 'react'
import { useAccount, useBalance, useReadContract } from 'wagmi'
import { erc20Abi, formatUnits, parseEther, parseUnits } from 'viem'
import { presaleAbi } from '../abi/Presale'
import type { Deployment } from '../config/deployments'
import type { PresaleState } from '../hooks/usePresale'
import type { useAccountState } from '../hooks/usePresale'
import { useTx } from '../hooks/useTx'
import { formatAmount } from '../utils/format'
import { ethToUsd, stableToUsd, tokensForUsd } from '../utils/presale'
import type { SaleStatus } from '../utils/presale'
import { TxStatus } from './TxStatus'

type PayWith = 'eth' | 'usdt' | 'usdc'
const LABELS: Record<PayWith, string> = { eth: 'ETH', usdt: 'tUSDT', usdc: 'tUSDC' }

type Props = {
  deployment: Deployment
  state: PresaleState
  account: ReturnType<typeof useAccountState>['data']
  phase: number
  status: SaleStatus
}

export function BuyPanel({ deployment, state, account, phase, status }: Props) {
  const { address, isConnected } = useAccount()
  const [payWith, setPayWith] = useState<PayWith>('eth')
  const [input, setInput] = useState('')
  const approveTx = useTx()
  const buyTx = useTx()

  const token = payWith === 'eth' ? undefined : deployment[payWith]
  const { data: ethBalance } = useBalance({ address, query: { refetchInterval: 4_000 } })
  const { data: decimals } = useReadContract({
    address: token,
    abi: erc20Abi,
    functionName: 'decimals',
    query: { enabled: !!token },
  })

  // Parse the input in the payment token's units
  const tokenDecimals = payWith === 'eth' ? 18 : decimals
  let amount = 0n
  try {
    if (input && tokenDecimals !== undefined) {
      amount = payWith === 'eth' ? parseEther(input) : parseUnits(input, tokenDecimals)
    }
  } catch {
    amount = 0n
  }

  const balance = payWith === 'eth' ? ethBalance?.value : account?.stableBalance[payWith]
  const allowance = payWith === 'eth' ? undefined : account?.allowance[payWith]
  const needsApproval = payWith !== 'eth' && amount > 0n && (allowance ?? 0n) < amount

  // Preview mirrors the contract: USD value (18 decimals) priced at the effective phase
  const usdValue =
    payWith === 'eth'
      ? state.etherPrice !== undefined
        ? ethToUsd(amount, state.etherPrice)
        : undefined
      : tokenDecimals !== undefined
        ? stableToUsd(amount, tokenDecimals)
        : undefined
  const tokensOut = usdValue !== undefined ? tokensForUsd(usdValue, state.phases[phase].price) : undefined
  const remaining = state.maxSellingAmount - state.totalSold

  const problem = !isConnected
    ? 'Connect your wallet to buy.'
    : status === 'upcoming'
      ? 'The presale has not started yet.'
      : status === 'ended'
        ? 'The presale has ended.'
        : account?.isBlacklisted
          ? 'This address is blacklisted.'
          : payWith === 'eth' && state.etherPrice === undefined
            ? 'The ETH price feed is unavailable. Pay with a stablecoin instead.'
            : balance !== undefined && amount > balance
              ? `Insufficient ${LABELS[payWith]} balance.`
              : tokensOut !== undefined && tokensOut > remaining
                ? 'Not enough tokens left for this purchase.'
                : undefined

  const busy = approveTx.isPending || buyTx.isPending
  const canSubmit = !problem && amount > 0n && tokensOut !== undefined && tokensOut > 0n && !busy

  async function approve() {
    if (!token) return
    buyTx.reset()
    await approveTx.send({ address: token, abi: erc20Abi, functionName: 'approve', args: [deployment.presale, amount] }).catch(() => {})
  }

  async function buy() {
    approveTx.reset()
    const request =
      payWith === 'eth'
        ? buyTx.send({ address: deployment.presale, abi: presaleAbi, functionName: 'buyWithEther', value: amount })
        : buyTx.send({
            address: deployment.presale,
            abi: presaleAbi,
            functionName: 'buyWithStable',
            args: [token!, amount],
          })
    if (await request.catch(() => undefined)) setInput('')
  }

  function selectToken(next: PayWith) {
    setPayWith(next)
    setInput('')
    approveTx.reset()
    buyTx.reset()
  }

  return (
    <section className="card">
      <h2>Buy {state.saleTokenSymbol}</h2>

      <div className="tabs" role="tablist">
        {(Object.keys(LABELS) as PayWith[]).map((k) => (
          <button
            key={k}
            role="tab"
            aria-selected={payWith === k}
            className={payWith === k ? 'tab active' : 'tab'}
            onClick={() => selectToken(k)}
          >
            {LABELS[k]}
          </button>
        ))}
      </div>

      <label className="field">
        <span className="field-row">
          <span>You pay</span>
          {balance !== undefined && tokenDecimals !== undefined && (
            <button
              className="link"
              onClick={() => setInput(formatUnits(balance, tokenDecimals))}
              type="button"
            >
              Balance: {formatAmount(balance, tokenDecimals)} {LABELS[payWith]}
            </button>
          )}
        </span>
        <div className="input-wrap">
          <input
            inputMode="decimal"
            placeholder="0.0"
            value={input}
            onChange={(e) => setInput(e.target.value.replace(',', '.'))}
          />
          <span className="unit">{LABELS[payWith]}</span>
        </div>
      </label>

      <div className="preview">
        <span className="muted">You receive</span>
        <strong>
          {tokensOut !== undefined ? formatAmount(tokensOut) : '—'} {state.saleTokenSymbol}
        </strong>
      </div>
      {usdValue !== undefined && amount > 0n && <p className="muted small">≈ ${formatAmount(usdValue)}</p>}

      {problem && amount > 0n ? <p className="warning">{problem}</p> : !isConnected && <p className="muted">{problem}</p>}

      {needsApproval ? (
        <button className="btn primary" disabled={!canSubmit} onClick={approve}>
          {approveTx.isPending ? 'Approving…' : `1/2 · Approve ${LABELS[payWith]}`}
        </button>
      ) : (
        <button className="btn primary" disabled={!canSubmit} onClick={buy}>
          {buyTx.isPending ? 'Buying…' : payWith === 'eth' ? 'Buy' : 'Buy · 2/2'}
        </button>
      )}

      <TxStatus {...approveTx} successText={`${LABELS[payWith]} approved. You can buy now.`} />
      <TxStatus {...buyTx} successText="Purchase confirmed. Tokens can be claimed after the presale ends." />
    </section>
  )
}
