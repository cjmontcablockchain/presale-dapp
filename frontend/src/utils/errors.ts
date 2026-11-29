import { BaseError, ContractFunctionRevertedError, UserRejectedRequestError } from 'viem'

// Human-readable messages for the custom errors defined in Presale.sol and TestStablecoin.sol
const contractErrors: Record<string, string> = {
  Blacklisted: 'This address is blacklisted and cannot buy.',
  PresaleNotStarted: 'The presale has not started yet.',
  PresaleEnded: 'The presale has ended.',
  PresaleNotEnded: 'Tokens can be claimed once the presale has ended.',
  IncorrectToken: 'This token is not accepted.',
  ZeroAmount: 'The amount is too small.',
  SoldOut: 'Not enough tokens left for this purchase.',
  NothingToClaim: 'You have no tokens to claim.',
  StalePrice: 'The ETH price feed is outdated. Try again later or pay with a stablecoin.',
  InvalidPrice: 'The ETH price feed returned an invalid price.',
  TransferFailed: 'The ETH transfer failed.',
  InsufficientExcessTokens: 'Those sale tokens are owed to buyers and cannot be withdrawn.',
  OwnableUnauthorizedAccount: 'Only the owner can do this.',
  FaucetLimitExceeded: 'The faucet gives at most 10,000 tokens per request.',
  ERC20InsufficientBalance: 'Insufficient token balance.',
  ERC20InsufficientAllowance: 'Insufficient allowance. Approve the token first.',
}

export function getErrorMessage(error: unknown): string {
  if (error instanceof BaseError) {
    if (error.walk((e) => e instanceof UserRejectedRequestError)) return 'Transaction rejected in the wallet.'

    const revert = error.walk((e) => e instanceof ContractFunctionRevertedError)
    if (revert instanceof ContractFunctionRevertedError) {
      const name = revert.data?.errorName
      if (name && contractErrors[name]) return contractErrors[name]
      if (name) return `Transaction reverted: ${name}`
      if (revert.reason) return revert.reason
    }
    return error.shortMessage
  }
  return error instanceof Error ? error.message : 'Unexpected error'
}
