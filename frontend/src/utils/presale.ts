export const PRICE_DECIMALS = 10n ** 8n

export type Phase = { tokenLimit: bigint; price: bigint; endTime: bigint }

/**
 * Mirrors Presale._updatePhase(): the phase a purchase made now would be priced at.
 * The contract only stores the phase reached by the last purchase, so the stored value can lag behind.
 */
export function effectivePhase(phases: Phase[], storedPhase: number, totalSold: bigint, now: number): number {
  let phase = storedPhase
  while (
    phase < phases.length - 1 &&
    (totalSold >= phases[phase].tokenLimit || BigInt(Math.floor(now)) >= phases[phase].endTime)
  ) {
    phase++
  }
  return phase
}

/** Mirrors Presale._registerPurchase(): tokens received (18 decimals) for a USD amount (18 decimals). */
export function tokensForUsd(usdAmount: bigint, price: bigint): bigint {
  return (usdAmount * PRICE_DECIMALS) / price
}

/** USD value (18 decimals) of a stablecoin amount, as Presale.buyWithStable normalizes it. */
export function stableToUsd(amount: bigint, decimals: number): bigint {
  return amount * 10n ** BigInt(18 - decimals)
}

/** USD value (18 decimals) of an ETH amount, given getEtherPrice() (18 decimals). */
export function ethToUsd(wei: bigint, etherPrice: bigint): bigint {
  return (wei * etherPrice) / 10n ** 18n
}

export type SaleStatus = 'upcoming' | 'live' | 'ended'

/** Mirrors the contract's time checks: buying is allowed from startingTime to endingTime inclusive. */
export function getSaleStatus(startingTime: bigint, endingTime: bigint, now: number): SaleStatus {
  if (now < Number(startingTime)) return 'upcoming'
  if (now > Number(endingTime)) return 'ended'
  return 'live'
}
