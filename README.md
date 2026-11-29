# Presale

[![CI](../../actions/workflows/test.yml/badge.svg)](../../actions/workflows/test.yml)

A multi-phase token presale: a smart contract plus a web dApp to use it. Buyers pay with **ETH, USDT or USDC**. Their purchased tokens are recorded on-chain and become claimable once the presale ends.

- **Contracts:** [Foundry](https://book.getfoundry.sh/), [OpenZeppelin Contracts v5](https://docs.openzeppelin.com/contracts/5.x/), and a [Chainlink](https://docs.chain.link/data-feeds) ETH/USD price feed.
- **Frontend:** React, TypeScript, wagmi, viem and RainbowKit. See [frontend/README.md](frontend/README.md).

## How it works

```
 buyer ──ETH / USDT / USDC──▶ Presale ──payment──▶ fundsReceiver
                                 │
                                 └─ records userTokenBalance
                                          │
                     after endingTime ────┴──▶ claim() ──sale tokens──▶ buyer
```

1. **Buy**: between `startingTime` and `endingTime`, users call `buyWithStable(token, amount)` or `buyWithEther()`. The payment is forwarded straight to `fundsReceiver`, so the contract never holds buyer funds.
2. **Claim**: after `endingTime`, users call `claim()` to receive their tokens. They are always available, because the constructor pulls the full `maxSellingAmount` of sale tokens from the deployer.

### Phases

The presale has 3 phases. Each one is configured as `[tokenLimit, price, endTime]`:

| Field        | Meaning                                                      | Units                           |
| ------------ | ------------------------------------------------------------ | ------------------------------- |
| `tokenLimit` | Cumulative `totalSold` at which the next phase starts        | 18 decimals                     |
| `price`      | Price per token                                              | USD, 8 decimals (`5e5` = $0.005) |
| `endTime`    | Timestamp at which the next phase starts                     | Unix seconds                    |

The phase moves forward at the start of each purchase if its token limit has been reached **or** its time has run out. Several phases can be skipped at once, and the last phase never moves forward. A purchase is priced at the price of the phase it starts in.

### Units

- Token amounts always use 18 decimals.
- Stablecoin payments are normalized to 18 decimals from the stablecoin's own `decimals()`. That is 6 for USDT and USDC, and 18 for a DAI-like token. Each stablecoin is counted as 1 USD.
- ETH is converted to USD with Chainlink's 8-decimal price, scaled to 18 decimals.

## Design decisions

### Constructor config struct

The constructor takes a single `PresaleConfig` struct instead of 10 separate arguments:

```solidity
new Presale(
    Presale.PresaleConfig({
        saleToken: SALE_TOKEN,
        usdt: USDT,
        usdc: USDC,
        fundsReceiver: RECEIVER,
        dataFeed: ETH_USD_FEED,
        maxSellingAmount: 30_000_000e18,
        startingTime: start,
        endingTime: end,
        maxPriceAge: 4500,
        phases: phases
    })
);
```

- **Why**: with the optimizer enabled, ABI-decoding 10 constructor arguments (one of them a `uint256[3][3]`) failed to compile with a *Stack too deep* error.
- **Alternative considered**: compiling with `via_ir = true`. It would have kept the original signature, but compilation and coverage runs become much slower.
- **Side benefits**: every value is passed by name. This rules out silently swapping same-typed arguments such as `startingTime` and `endingTime` at deployment. Adding a new parameter does not change any argument order. Uniswap V3 uses the same pattern (parameter structs) in its core functions.

### Funding the presale at deployment

The constructor pulls `maxSellingAmount` sale tokens from the deployer with `safeTransferFrom`. A presale can therefore never exist without the tokens it sells, and no manual funding step can be forgotten.

The catch: `transferFrom` needs an allowance, and the deployer has to approve an address before the contract exists. `CREATE` addresses depend only on the deployer and its nonce, so the deploy scripts compute it first:

```solidity
// approve() uses the current nonce, so the presale is deployed with the next one
address predicted = vm.computeCreateAddress(deployer, vm.getNonce(deployer) + 1);
saleToken.approve(predicted, maxSellingAmount);
Presale presale = new Presale(config);
require(address(presale) == predicted);
```

### Custom errors

Reverts use custom errors (`revert InvalidPresaleTimes()`) instead of `require` with a string:

- **Gas**: they are cheaper at deployment and on revert, because no strings are stored in the bytecode.
- **Testing and integration**: they are matched by selector in tests and frontends (`vm.expectRevert(Presale.SoldOut.selector)`).
- **Consistency**: OpenZeppelin Contracts v5 uses the same convention.

## Security considerations

| Topic                     | Decision                                                                                                                                                                                                                                       |
| ------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Oracle staleness**      | `getEtherPrice()` reverts if the Chainlink answer is older than `maxPriceAge`. This value is set in the constructor because heartbeats differ per network (ETH/USD is 3600s on mainnet). It also reverts if the price is `<= 0`, so a negative `int256` can never be cast into a huge `uint256`. |
| **Owner powers**          | The owner can blacklist buyers and recover stray tokens or ETH. `emergencyERC20Withdraw` **cannot** withdraw sale tokens that are still owed to buyers (`totalSold - totalClaimed`), so buyers can always claim what they bought.                            |
| **Non-standard ERC20s**   | All token transfers use OpenZeppelin `SafeERC20`. This supports USDT, whose `transfer`/`approve` return no value. It is covered by the mainnet fork test.                                                                                          |
| **Reentrancy**            | Every external function follows checks-effects-interactions: balances and `totalSold` are updated before any external call.                                                                                                                   |
| **Timestamp dependence**  | `block.timestamp` is only compared against dates on a scale of days or hours. Validator drift of a few seconds does not matter. Each use is documented and only that line is excluded from the linter.                                       |
| **Supply cap**            | A purchase that would push `totalSold` over `maxSellingAmount` reverts.                                                                                                                                                                        |
| **Demo contracts**        | `src/demo/TestStablecoin.sol` has a public faucet so anyone can try the testnet demo. It must never be deployed on mainnet.                                                                                                                     |

### Known limitations and production improvements

These are out of scope for this project, but they would be needed before a real launch:

- **Ownership**: use a multisig (e.g. Safe) and `Ownable2Step` instead of a single EOA.
- **Pausing**: add `Pausable` so sales can be halted during an incident.
- **Sequencer uptime**: on L2 networks, check the Chainlink sequencer uptime feed.
- **Phase-crossing purchases**: a single large purchase that crosses a phase limit is priced entirely at the starting phase. A production version could split it across phases.
- **Audit**: an independent security audit.

## Getting started

```shell
git clone --recurse-submodules <repo-url>
cd Presale
forge build
```

### Tests

```shell
forge test                 # unit + fuzz tests (fork tests are skipped)
forge coverage --no-match-coverage "(test|script)"
```

The mainnet fork tests run against the real Chainlink feed, USDT and USDC:

```shell
MAINNET_RPC_URL=<your-rpc-url> forge test --mc PresaleForkTest
```

| Suite                       | What it covers                                                                       |
| --------------------------- | ------------------------------------------------------------------------------------ |
| `test/Presale.t.sol`        | Constructor validation, purchases, phase transitions, claims, admin and access control, plus fuzz tests on pricing and `totalSold` accounting |
| `test/Presale.fork.t.sol`   | Live Chainlink price, buying with real USDC and real USDT on a mainnet fork          |
| `test/Tokens.t.sol`         | Sale token supply and the test stablecoin faucet                                     |

Coverage of `src/Presale.sol` is about 99% of lines. `PresaleToken` and `TestStablecoin` are at 100%.

### Demo deployment (Anvil or Sepolia)

`script/DeployDemo.s.sol` deploys the full demo and writes the addresses to `frontend/src/deployments/<chainId>.json` for the frontend. The demo is the sale token, two test stablecoins and the presale. On Anvil it also deploys a mock price feed; on Sepolia it uses the real Chainlink ETH/USD feed.

```shell
# Local (see frontend/README.md for the full walkthrough)
anvil
forge script script/DeployDemo.s.sol --rpc-url http://127.0.0.1:8545 --private-key <anvil-key> --broadcast

# Sepolia
forge script script/DeployDemo.s.sol --rpc-url sepolia --account <keystore-name> --broadcast --verify
```

### Production deployment

`script/DeployPresale.s.sol` deploys only the presale, for existing tokens. The deployer must hold at least `MAX_SELLING_AMOUNT` sale tokens. Copy `.env.example` to `.env`, fill in the values, then:

```shell
source .env
forge script script/DeployPresale.s.sol --rpc-url $RPC_URL --account <keystore-name> --broadcast --verify
```

`--account` uses a Foundry encrypted keystore (`cast wallet import`), which keeps private keys out of `.env`.

## Project structure

```
src/
├── Presale.sol                 # Presale contract
├── PresaleToken.sol            # Fixed-supply ERC20 being sold
├── interfaces/IAggregator.sol  # Minimal Chainlink price feed interface
└── demo/TestStablecoin.sol     # Testnet stablecoin with a public faucet
test/
├── Presale.t.sol               # Unit + fuzz tests
├── Presale.fork.t.sol          # Mainnet fork tests
├── Tokens.t.sol                # PresaleToken + TestStablecoin tests
└── mocks/                      # MockERC20, MockAggregator
script/
├── DeployPresale.s.sol         # Production deployment (presale only)
└── DeployDemo.s.sol            # Full demo on Anvil or Sepolia
frontend/                       # React dApp (see frontend/README.md)
```

## License

MIT
