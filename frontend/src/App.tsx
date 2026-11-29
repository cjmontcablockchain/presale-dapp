import { ConnectButton } from '@rainbow-me/rainbowkit'
import { useAccount, useChainId } from 'wagmi'
import { AccountPanel } from './components/AccountPanel'
import { AdminPanel } from './components/AdminPanel'
import { BuyPanel } from './components/BuyPanel'
import { RecentPurchases } from './components/RecentPurchases'
import { SaleStats } from './components/SaleStats'
import { deployments, getDeployment } from './config/deployments'
import { useChainTime } from './hooks/useChainTime'
import { useAccountState, usePresale } from './hooks/usePresale'
import { effectivePhase, getSaleStatus } from './utils/presale'

export default function App() {
  const chainId = useChainId()
  const { address } = useAccount()
  const deployment = getDeployment(chainId)

  const presale = usePresale(deployment)
  const account = useAccountState(deployment, address)
  const now = useChainTime()

  const state = presale.data
  const ready = deployment && state && now !== undefined
  const status = ready ? getSaleStatus(state.startingTime, state.endingTime, now) : undefined
  const phase = ready ? effectivePhase(state.phases, state.storedPhase, state.totalSold, now) : 0
  const isOwner = !!address && !!state && address.toLowerCase() === state.owner.toLowerCase()

  return (
    <>
      <header className="header">
        <div className="brand">
          <span className="logo" aria-hidden>
            ◆
          </span>
          <span>Presale dApp</span>
        </div>
        <ConnectButton chainStatus="icon" showBalance={false} />
      </header>

      <main className="container">
        <div className="intro">
          <h1>Token presale</h1>
          <p className="muted">
            Buy with ETH or stablecoins across three price phases. Tokens become claimable once the sale ends.
          </p>
        </div>

        {Object.keys(deployments).length === 0 ? (
          <p className="card warning">
            No contracts deployed yet. Run <code>script/DeployDemo.s.sol</code> first (see the README).
          </p>
        ) : !deployment ? (
          <p className="card warning">This network is not supported. Switch network in your wallet.</p>
        ) : presale.error && !state ? (
          <p className="card warning">Could not read the presale contract. Is the node running and the contract deployed?</p>
        ) : !ready || !status ? (
          <p className="card muted">Loading presale…</p>
        ) : (
          <>
            <SaleStats state={state} now={now} phase={phase} status={status} />
            <div className="grid">
              <BuyPanel deployment={deployment} state={state} account={account.data} phase={phase} status={status} />
              <AccountPanel deployment={deployment} state={state} account={account.data} status={status} />
            </div>
            <RecentPurchases deployment={deployment} symbol={state.saleTokenSymbol} />
            {isOwner && <AdminPanel deployment={deployment} state={state} />}
          </>
        )}
      </main>

      <footer className="footer muted small">
        {deployment && (
          <>
            Presale contract: <code>{deployment.presale}</code>
          </>
        )}
      </footer>
    </>
  )
}
