import { useReadContracts } from 'wagmi'
import { erc20Abi, zeroAddress, type Address } from 'viem'
import { presaleAbi } from '../abi/Presale'
import type { Deployment } from '../config/deployments'
import type { Phase } from '../utils/presale'

const REFRESH_MS = 4_000

export type PresaleState = {
  owner: Address
  totalSold: bigint
  totalClaimed: bigint
  maxSellingAmount: bigint
  startingTime: bigint
  endingTime: bigint
  storedPhase: number
  phases: Phase[]
  /** ETH/USD with 18 decimals. Undefined when the oracle call reverts (e.g. stale price). */
  etherPrice?: bigint
  saleTokenSymbol: string
  presaleTokenBalance: bigint
}

/** Reads every public value of the presale in one multicall. */
export function usePresale(deployment: Deployment | undefined) {
  const presale = { address: deployment?.presale, abi: presaleAbi } as const
  const phaseCalls = [0n, 1n, 2n].flatMap((i) =>
    [0n, 1n, 2n].map((j) => ({ ...presale, functionName: 'phases', args: [i, j] }) as const),
  )

  const query = useReadContracts({
    contracts: [
      { ...presale, functionName: 'owner' },
      { ...presale, functionName: 'totalSold' },
      { ...presale, functionName: 'totalClaimed' },
      { ...presale, functionName: 'maxSellingAmount' },
      { ...presale, functionName: 'startingTime' },
      { ...presale, functionName: 'endingTime' },
      { ...presale, functionName: 'currentPhase' },
      { ...presale, functionName: 'getEtherPrice' },
      { address: deployment?.saleToken, abi: erc20Abi, functionName: 'symbol' },
      { address: deployment?.saleToken, abi: erc20Abi, functionName: 'balanceOf', args: [deployment?.presale ?? zeroAddress] },
      ...phaseCalls,
    ],
    query: { enabled: !!deployment, refetchInterval: REFRESH_MS },
  })

  const r = query.data
  let data: PresaleState | undefined
  // Every call except getEtherPrice (index 7) must succeed for the state to be usable
  if (r && r.every((c, i) => i === 7 || c.status === 'success')) {
    const phaseValues = r.slice(10).map((c) => c.result as bigint)
    data = {
      owner: r[0].result as Address,
      totalSold: r[1].result as bigint,
      totalClaimed: r[2].result as bigint,
      maxSellingAmount: r[3].result as bigint,
      startingTime: r[4].result as bigint,
      endingTime: r[5].result as bigint,
      storedPhase: Number(r[6].result),
      etherPrice: r[7].status === 'success' ? (r[7].result as bigint) : undefined,
      saleTokenSymbol: r[8].result as string,
      presaleTokenBalance: r[9].result as bigint,
      phases: [0, 1, 2].map((i) => ({
        tokenLimit: phaseValues[i * 3],
        price: phaseValues[i * 3 + 1],
        endTime: phaseValues[i * 3 + 2],
      })),
    }
  }

  return { data, isLoading: query.isLoading, error: query.error, refetch: query.refetch }
}

/** Values that depend on the connected account. */
export function useAccountState(deployment: Deployment | undefined, account: Address | undefined) {
  const enabled = !!deployment && !!account
  const user = account ?? zeroAddress
  const spender = deployment?.presale ?? zeroAddress
  const presale = { address: deployment?.presale, abi: presaleAbi } as const
  const erc20 = (token: Address | undefined) => ({ address: token, abi: erc20Abi }) as const

  const query = useReadContracts({
    contracts: [
      { ...presale, functionName: 'userTokenBalance', args: [user] },
      { ...presale, functionName: 'isBlackListed', args: [user] },
      { ...erc20(deployment?.saleToken), functionName: 'balanceOf', args: [user] },
      { ...erc20(deployment?.usdt), functionName: 'balanceOf', args: [user] },
      { ...erc20(deployment?.usdc), functionName: 'balanceOf', args: [user] },
      { ...erc20(deployment?.usdt), functionName: 'allowance', args: [user, spender] },
      { ...erc20(deployment?.usdc), functionName: 'allowance', args: [user, spender] },
    ],
    allowFailure: false,
    query: { enabled, refetchInterval: REFRESH_MS },
  })

  const r = query.data
  return {
    data: r && {
      purchased: r[0],
      isBlacklisted: r[1],
      saleTokenBalance: r[2],
      stableBalance: { usdt: r[3], usdc: r[4] },
      allowance: { usdt: r[5], usdc: r[6] },
    },
    refetch: query.refetch,
  }
}
