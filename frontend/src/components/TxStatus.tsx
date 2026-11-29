import { useAccount } from 'wagmi'
import { shortAddress } from '../utils/format'

type Props = {
  hash?: `0x${string}`
  isPending: boolean
  isWaitingWallet: boolean
  confirmed: boolean
  error?: string
  successText?: string
}

/** Feedback line for a transaction: waiting for the wallet, mining, confirmed or failed. */
export function TxStatus({ hash, isPending, isWaitingWallet, confirmed, error, successText = 'Confirmed' }: Props) {
  const { chain } = useAccount()
  const explorer = chain?.blockExplorers?.default.url
  const link = hash && explorer ? `${explorer}/tx/${hash}` : undefined

  if (error) return <p className="tx tx-error">{error}</p>
  if (isWaitingWallet) return <p className="tx">Confirm the transaction in your wallet…</p>
  if (isPending) return <p className="tx">Waiting for confirmation… {hash && <TxLink hash={hash} link={link} />}</p>
  if (confirmed) {
    return (
      <p className="tx tx-success">
        {successText} {hash && <TxLink hash={hash} link={link} />}
      </p>
    )
  }
  return null
}

function TxLink({ hash, link }: { hash: string; link?: string }) {
  return link ? (
    <a href={link} target="_blank" rel="noreferrer">
      {shortAddress(hash)}
    </a>
  ) : (
    <code>{shortAddress(hash)}</code>
  )
}
