import { parseUnits } from 'viem'
import { presaleAbi } from '../abi/Presale'
import { testStablecoinAbi } from '../abi/TestStablecoin'
import type { Deployment } from '../config/deployments'
import type { PresaleState, useAccountState } from '../hooks/usePresale'
import { useTx } from '../hooks/useTx'
import { formatAmount } from '../utils/format'
import type { SaleStatus } from '../utils/presale'
import { TxStatus } from './TxStatus'

type Props = {
  deployment: Deployment
  state: PresaleState
  account: ReturnType<typeof useAccountState>['data']
  status: SaleStatus
}

const FAUCET_AMOUNT = parseUnits('1000', 6)

export function AccountPanel({ deployment, state, account, status }: Props) {
  const claimTx = useTx()
  const faucetTx = useTx()
  const symbol = state.saleTokenSymbol
  const purchased = account?.purchased ?? 0n

  function claim() {
    claimTx.send({ address: deployment.presale, abi: presaleAbi, functionName: 'claim' }).catch(() => {})
  }

  function faucet(token: 'usdt' | 'usdc') {
    faucetTx
      .send({ address: deployment[token], abi: testStablecoinAbi, functionName: 'faucet', args: [FAUCET_AMOUNT] })
      .catch(() => {})
  }

  return (
    <section className="card">
      <h2>Your position</h2>

      {!account ? (
        <p className="muted">Connect your wallet to see your tokens.</p>
      ) : (
        <>
          <dl className="rows">
            <div>
              <dt>Purchased, not yet claimed</dt>
              <dd>
                {formatAmount(purchased)} {symbol}
              </dd>
            </div>
            <div>
              <dt>In your wallet</dt>
              <dd>
                {formatAmount(account.saleTokenBalance)} {symbol}
              </dd>
            </div>
          </dl>

          <button
            className="btn primary"
            disabled={status !== 'ended' || purchased === 0n || claimTx.isPending}
            onClick={claim}
          >
            {claimTx.isPending ? 'Claiming…' : 'Claim tokens'}
          </button>
          {status !== 'ended' && <p className="muted small">Claims open when the presale ends.</p>}
          <TxStatus {...claimTx} successText="Tokens claimed." />

          <h3>Test stablecoins</h3>
          <p className="muted small">
            This demo runs on a testnet. Get free test stablecoins to try buying with them.
          </p>
          <dl className="rows">
            <div>
              <dt>tUSDT</dt>
              <dd>{formatAmount(account.stableBalance.usdt, 6)}</dd>
            </div>
            <div>
              <dt>tUSDC</dt>
              <dd>{formatAmount(account.stableBalance.usdc, 6)}</dd>
            </div>
          </dl>
          <div className="button-row">
            <button className="btn" disabled={faucetTx.isPending} onClick={() => faucet('usdt')}>
              Get 1,000 tUSDT
            </button>
            <button className="btn" disabled={faucetTx.isPending} onClick={() => faucet('usdc')}>
              Get 1,000 tUSDC
            </button>
          </div>
          <TxStatus {...faucetTx} successText="Test tokens received." />
        </>
      )}
    </section>
  )
}
