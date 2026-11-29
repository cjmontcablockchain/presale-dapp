import { useEffect, useRef, useState } from 'react'
import { useBlock } from 'wagmi'

const TICK_MS = 500

/**
 * Current time as the contract sees it, in seconds.
 * Uses the latest block timestamp instead of the local clock, so it also works on Anvil
 * after moving time forward (`evm_increaseTime`), and advances smoothly between blocks.
 */
export function useChainTime(): number | undefined {
  const { data: block } = useBlock({ watch: true })
  const anchor = useRef<{ chain: number; local: number }>(undefined)
  const [now, setNow] = useState<number>()

  useEffect(() => {
    if (block) anchor.current = { chain: Number(block.timestamp), local: Date.now() / 1000 }
  }, [block])

  useEffect(() => {
    const id = setInterval(() => {
      const a = anchor.current
      if (a) setNow(a.chain + Math.max(0, Date.now() / 1000 - a.local))
    }, TICK_MS)
    return () => clearInterval(id)
  }, [])

  return now
}
