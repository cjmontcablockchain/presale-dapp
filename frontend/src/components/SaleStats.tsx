import type { PresaleState } from '../hooks/usePresale'
import { formatAmount, formatDate, formatDuration, formatPrice8 } from '../utils/format'
import type { SaleStatus } from '../utils/presale'

type Props = { state: PresaleState; now: number; phase: number; status: SaleStatus }

export function SaleStats({ state, now, phase, status }: Props) {
  const sold = state.totalSold
  const progress = state.maxSellingAmount > 0n ? Number((sold * 10_000n) / state.maxSellingAmount) / 100 : 0
  const symbol = state.saleTokenSymbol

  const countdown =
    status === 'upcoming'
      ? { label: 'Starts in', seconds: Number(state.startingTime) - now }
      : status === 'live'
        ? { label: 'Ends in', seconds: Number(state.endingTime) - now }
        : undefined

  return (
    <section className="card stats">
      <div className="stats-header">
        <span className={`badge badge-${status}`}>
          {status === 'upcoming' ? 'Upcoming' : status === 'live' ? `Live · Phase ${phase + 1}` : 'Ended'}
        </span>
        {countdown ? (
          <span className="countdown">
            {countdown.label} <strong>{formatDuration(countdown.seconds)}</strong>
          </span>
        ) : (
          <span className="countdown">Claims are open</span>
        )}
      </div>

      <div className="kpis">
        <Kpi label="Current price" value={formatPrice8(state.phases[phase].price)} />
        <Kpi label="Tokens sold" value={`${formatAmount(sold, 18, true)} ${symbol}`} />
        <Kpi label="ETH price" value={state.etherPrice ? `$${formatAmount(state.etherPrice)}` : 'Unavailable'} />
      </div>

      <div className="progress" role="progressbar" aria-valuenow={progress} aria-valuemin={0} aria-valuemax={100}>
        <div className="progress-bar" style={{ width: `${Math.min(progress, 100)}%` }} />
      </div>
      <p className="muted small">
        {formatAmount(sold, 18, true)} / {formatAmount(state.maxSellingAmount, 18, true)} {symbol} ({progress}%)
      </p>

      <table className="phases">
        <thead>
          <tr>
            <th>Phase</th>
            <th>Price</th>
            <th>Until sold</th>
            <th>Or until</th>
          </tr>
        </thead>
        <tbody>
          {state.phases.map((p, i) => (
            <tr key={i} className={i === phase && status !== 'ended' ? 'active' : i < phase ? 'done' : ''}>
              <td>{i + 1}</td>
              <td>{formatPrice8(p.price)}</td>
              <td>
                {formatAmount(p.tokenLimit, 18, true)} {symbol}
              </td>
              <td>{formatDate(p.endTime)}</td>
            </tr>
          ))}
        </tbody>
      </table>
    </section>
  )
}

function Kpi({ label, value }: { label: string; value: string }) {
  return (
    <div className="kpi">
      <span className="muted small">{label}</span>
      <strong>{value}</strong>
    </div>
  )
}
