import { formatUnits } from 'viem'

const compact = new Intl.NumberFormat('en-US', { notation: 'compact', maximumFractionDigits: 2 })
const standard = new Intl.NumberFormat('en-US', { maximumFractionDigits: 2 })

/** Formats a bigint amount with the given decimals, e.g. 1,234.5 or 12.3M when `short`. */
export function formatAmount(value: bigint, decimals = 18, short = false): string {
  const n = Number(formatUnits(value, decimals))
  return (short ? compact : standard).format(n)
}

/** Formats a USD price stored with 8 decimals (Presale phase prices, Chainlink answers). */
export function formatPrice8(value: bigint): string {
  return `$${Number(formatUnits(value, 8)).toLocaleString('en-US', { maximumFractionDigits: 6 })}`
}

export function formatDuration(seconds: number): string {
  if (seconds <= 0) return '0s'
  const d = Math.floor(seconds / 86400)
  const h = Math.floor((seconds % 86400) / 3600)
  const m = Math.floor((seconds % 3600) / 60)
  const s = Math.floor(seconds % 60)
  if (d > 0) return `${d}d ${h}h ${m}m`
  if (h > 0) return `${h}h ${m}m ${s}s`
  return `${m}m ${s}s`
}

export function shortAddress(address: string): string {
  return `${address.slice(0, 6)}…${address.slice(-4)}`
}

export function formatDate(timestamp: bigint | number): string {
  return new Date(Number(timestamp) * 1000).toLocaleString('en-GB', { dateStyle: 'medium', timeStyle: 'short' })
}
