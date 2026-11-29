import { useState } from 'react'
import { useBalance, useReadContract } from 'wagmi'
import { isAddress } from 'viem'
import { presaleAbi } from '../abi/Presale'
import type { Deployment } from '../config/deployments'
import type { PresaleState } from '../hooks/usePresale'
import { useTx } from '../hooks/useTx'
import { formatAmount } from '../utils/format'
import { TxStatus } from './TxStatus'

/** Owner-only actions. Only rendered when the connected wallet is the presale owner. */
export function AdminPanel({ deployment, state }: { deployment: Deployment; state: PresaleState }) {
  const [target, setTarget] = useState('')
  const blacklistTx = useTx()
  const withdrawTx = useTx()

  const validTarget = isAddress(target)
  const { data: targetBlacklisted } = useReadContract({
    address: deployment.presale,
    abi: presaleAbi,
    functionName: 'isBlackListed',
    args: validTarget ? [target] : undefined,
    query: { enabled: validTarget, refetchInterval: 4_000 },
  })
  const { data: ethBalance } = useBalance({ address: deployment.presale, query: { refetchInterval: 4_000 } })

  // Mirrors emergencyERC20Withdraw: only sale tokens not owed to buyers can be withdrawn
  const owed = state.totalSold - state.totalClaimed
  const withdrawable = state.presaleTokenBalance > owed ? state.presaleTokenBalance - owed : 0n

  function setBlacklist(add: boolean) {
    if (!validTarget) return
    blacklistTx
      .send({
        address: deployment.presale,
        abi: presaleAbi,
        functionName: add ? 'blackList' : 'removeBlacklist',
        args: [target],
      })
      .catch(() => {})
  }

  function withdrawTokens() {
    withdrawTx
      .send({
        address: deployment.presale,
        abi: presaleAbi,
        functionName: 'emergencyERC20Withdraw',
        args: [deployment.saleToken, withdrawable],
      })
      .catch(() => {})
  }

  function withdrawEth() {
    withdrawTx
      .send({ address: deployment.presale, abi: presaleAbi, functionName: 'emergencyETHWithdraw' })
      .catch(() => {})
  }

  return (
    <section className="card admin">
      <h2>Admin</h2>
      <p className="muted small">Visible only to the contract owner.</p>

      <h3>Blacklist</h3>
      <div className="input-wrap">
        <input placeholder="0x… address" value={target} onChange={(e) => setTarget(e.target.value.trim())} />
      </div>
      {validTarget && (
        <p className="muted small">Status: {targetBlacklisted ? 'blacklisted' : 'not blacklisted'}</p>
      )}
      <div className="button-row">
        <button className="btn" disabled={!validTarget || blacklistTx.isPending} onClick={() => setBlacklist(true)}>
          Blacklist
        </button>
        <button className="btn" disabled={!validTarget || blacklistTx.isPending} onClick={() => setBlacklist(false)}>
          Remove
        </button>
      </div>
      <TxStatus {...blacklistTx} successText="Blacklist updated." />

      <h3>Emergency withdrawals</h3>
      <dl className="rows">
        <div>
          <dt>Sale tokens owed to buyers</dt>
          <dd>
            {formatAmount(owed)} {state.saleTokenSymbol}
          </dd>
        </div>
        <div>
          <dt>Withdrawable excess</dt>
          <dd>
            {formatAmount(withdrawable)} {state.saleTokenSymbol}
          </dd>
        </div>
        <div>
          <dt>Stray ETH in contract</dt>
          <dd>{formatAmount(ethBalance?.value ?? 0n)} ETH</dd>
        </div>
      </dl>
      <div className="button-row">
        <button className="btn danger" disabled={withdrawable === 0n || withdrawTx.isPending} onClick={withdrawTokens}>
          Withdraw excess {state.saleTokenSymbol}
        </button>
        <button className="btn danger" disabled={!ethBalance?.value || withdrawTx.isPending} onClick={withdrawEth}>
          Withdraw ETH
        </button>
      </div>
      <TxStatus {...withdrawTx} successText="Withdrawal confirmed." />
    </section>
  )
}
