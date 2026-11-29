# Presale dApp: frontend

React frontend for the [Presale contract](../README.md). There is no backend: the app reads the contract through an RPC node and sends transactions through the user's wallet.

**Stack:** Vite · React · TypeScript · [wagmi](https://wagmi.sh) · [viem](https://viem.sh) · [RainbowKit](https://rainbowkit.com)

## Features

- **Live sale status:** current phase and price, tokens sold, a countdown, the phase table and the ETH/USD price from Chainlink.
- **Buying with ETH, tUSDT or tUSDC:** shows a preview of the tokens you will receive and handles the approve → buy flow for stablecoins.
- **Your position:** purchased tokens and a claim button that works once the sale ends.
- **Test stablecoin faucet:** visitors can try the demo without asking for tokens.
- **Purchase history:** read directly from the `TokenBuy` events.
- **Admin panel:** visible only to the owner. Covers the blacklist and emergency withdrawals.
- **Readable errors:** the contract's custom errors are decoded into human-readable messages.

## How it is built

| Folder              | Contents                                                                                                                                                       |
| ------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `src/abi/`          | ABIs generated from the Foundry build by `npm run sync-abis`. They are typed `as const`, so wagmi type-checks every contract call. CI fails if they are out of date. |
| `src/deployments/`  | One JSON file per network, written by `script/DeployDemo.s.sol`. The app only offers networks that have a deployment.                                         |
| `src/hooks/`        | Contract reads batched into a single multicall (`usePresale`), transaction tracking (`useTx`), and chain time (`useChainTime`).                               |
| `src/utils/presale.ts` | Mirrors the contract's phase and pricing logic, so the purchase preview matches what the contract will do.                                                  |

The app uses the **latest block timestamp** as "now", not the local clock. That keeps the UI consistent with the contract, including on Anvil after moving time forward.

## Running locally

From the repository root:

```shell
# 1. Start a local chain
anvil

# 2. In another terminal: deploy the demo (writes src/deployments/31337.json)
#    Use the private key of "Account (0)" printed by anvil when it starts
forge script script/DeployDemo.s.sol --rpc-url http://127.0.0.1:8545 \
  --private-key <anvil-account-0-private-key> --broadcast

# 3. Start the frontend
cd frontend
npm install
npm run dev
```

Anvil's account #0 is a public test account with no real funds, and it becomes the presale owner. Never use its key on a real network. To use it, import it into MetaMask and add the network `http://127.0.0.1:8545` (chain id 31337).

To test claiming, move the local chain past the end of the presale:

```shell
cast rpc evm_increaseTime 7862400 && cast rpc evm_mine   # +91 days
```

## Configuration

Copy `.env.example` to `.env`. Both values are optional:

| Variable                         | Purpose                                                                              |
| -------------------------------- | ------------------------------------------------------------------------------------ |
| `VITE_WALLETCONNECT_PROJECT_ID`  | Enables WalletConnect for mobile wallets (free at [cloud.reown.com](https://cloud.reown.com)). Without it, only browser wallets are offered. |
| `VITE_SEPOLIA_RPC_URL`           | Your own Sepolia RPC (Alchemy, Infura). Without it, a public RPC is used.            |

After changing a contract, regenerate the ABIs:

```shell
forge build && npm run sync-abis
```
