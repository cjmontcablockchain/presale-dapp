import { connectorsForWallets, getDefaultConfig } from '@rainbow-me/rainbowkit'
import { injectedWallet } from '@rainbow-me/rainbowkit/wallets'
import { createConfig, http } from 'wagmi'
import { foundry, sepolia } from 'wagmi/chains'
import type { Chain } from 'viem'
import { deployments } from './deployments'

// Only offer the networks the contracts are actually deployed on (Sepolia first if present)
// With no deployment yet, keep Sepolia so the app still loads and can explain what is missing
const available: Chain[] = [sepolia, foundry].filter((c) => deployments[c.id])
const chains = (available.length > 0 ? available : [sepolia]) as [Chain, ...Chain[]]

const transports = {
  [sepolia.id]: http(import.meta.env.VITE_SEPOLIA_RPC_URL || undefined),
  [foundry.id]: http(),
}

const appName = 'Presale dApp'
const projectId = import.meta.env.VITE_WALLETCONNECT_PROJECT_ID as string | undefined

// WalletConnect (mobile wallets) needs a free project id from https://cloud.reown.com.
// Without it, fall back to browser-injected wallets such as MetaMask or Rabby.
export const wagmiConfig = projectId
  ? getDefaultConfig({ appName, projectId, chains, transports })
  : createConfig({
      chains,
      transports,
      connectors: connectorsForWallets([{ groupName: 'Browser wallet', wallets: [injectedWallet] }], {
        appName,
        projectId: 'unused',
      }),
    })

declare module 'wagmi' {
  interface Register {
    config: typeof wagmiConfig
  }
}
