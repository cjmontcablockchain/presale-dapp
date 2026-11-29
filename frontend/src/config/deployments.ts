import type { Address } from 'viem'

export type Deployment = {
  chainId: number
  presale: Address
  saleToken: Address
  usdt: Address
  usdc: Address
  dataFeed: Address
  startBlock: number
}

// Written by script/DeployDemo.s.sol: one JSON file per chain the demo is deployed on
const files = import.meta.glob<Deployment>('../deployments/*.json', { eager: true, import: 'default' })

export const deployments: Record<number, Deployment> = Object.fromEntries(
  Object.values(files).map((d) => [d.chainId, d]),
)

export function getDeployment(chainId: number | undefined): Deployment | undefined {
  return chainId === undefined ? undefined : deployments[chainId]
}
