import { useEffect } from 'react'
import { useQueryClient } from '@tanstack/react-query'
import { useWaitForTransactionReceipt, useWriteContract } from 'wagmi'
import { getErrorMessage } from '../utils/errors'

/**
 * Sends a contract write and tracks it until it is mined.
 * When the transaction is confirmed, every cached contract read is refreshed.
 */
export function useTx() {
  const queryClient = useQueryClient()
  const write = useWriteContract()
  const receipt = useWaitForTransactionReceipt({ hash: write.data })

  const confirmed = receipt.isSuccess && receipt.data.status === 'success'
  const reverted = receipt.isSuccess && receipt.data.status === 'reverted'

  useEffect(() => {
    if (confirmed) queryClient.invalidateQueries()
  }, [confirmed, queryClient])

  const error = write.error ?? receipt.error
  return {
    send: write.writeContractAsync,
    reset: write.reset,
    hash: write.data,
    isPending: write.isPending || (!!write.data && receipt.isLoading),
    isWaitingWallet: write.isPending,
    confirmed,
    error: reverted ? 'Transaction reverted.' : error ? getErrorMessage(error) : undefined,
  }
}
