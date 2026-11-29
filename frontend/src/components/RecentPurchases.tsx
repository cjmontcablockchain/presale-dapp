import { useQuery } from '@tanstack/react-query'
import { usePublicClient } from 'wagmi'
import { zeroAddress } from 'viem'
import { presaleAbi } from '../abi/Presale'
import type { Deployment } from '../config/deployments'
import { formatAmount, shortAddress } from '../utils/format'

const SHOWN = 10

/**
 * Purchase history read straight from the TokenBuy events, without a backend or indexer.
 * Fine for a demo; with many events an indexer (The Graph, Ponder) would scale better.
 */
export function RecentPurchases({ deployment, symbol }: { deployment: Deployment; symbol: string }) {
  const client = usePublicClient({ chainId: deployment.chainId })

  const { data: events, isLoading, error } = useQuery({
    queryKey: ['tokenBuyEvents', deployment.chainId, deployment.presale],
    queryFn: () =>
      client!.getContractEvents({
        address: deployment.presale,
        abi: presaleAbi,
        eventName: 'TokenBuy',
        fromBlock: BigInt(deployment.startBlock),
      }),
    enabled: !!client,
    refetchInterval: 8_000,
  })

  const stableSymbol = (token: string) =>
    token.toLowerCase() === deployment.usdt.toLowerCase() ? 'tUSDT' : 'tUSDC'

  const recent = [...(events ?? [])].reverse().slice(0, SHOWN)

  return (
    <section className="card">
      <h2>Recent purchases</h2>
      {isLoading && <p className="muted">Loading…</p>}
      {error && <p className="muted">Could not load the purchase history.</p>}
      {events && recent.length === 0 && <p className="muted">No purchases yet. Be the first!</p>}
      {recent.length > 0 && (
        <table className="history">
          <thead>
            <tr>
              <th>Buyer</th>
              <th>Paid</th>
              <th>Received</th>
            </tr>
          </thead>
          <tbody>
            {recent.map((e) => {
              const { user, paymentToken, amountPaid, tokensBought } = e.args
              const isEth = paymentToken === zeroAddress
              return (
                <tr key={`${e.transactionHash}-${e.logIndex}`}>
                  <td>
                    <code>{shortAddress(user!)}</code>
                  </td>
                  <td>
                    {formatAmount(amountPaid!, isEth ? 18 : 6)} {isEth ? 'ETH' : stableSymbol(paymentToken!)}
                  </td>
                  <td>
                    {formatAmount(tokensBought!, 18, true)} {symbol}
                  </td>
                </tr>
              )
            })}
          </tbody>
        </table>
      )}
    </section>
  )
}
