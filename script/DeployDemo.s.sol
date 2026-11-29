// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {Presale} from "../src/Presale.sol";
import {PresaleToken} from "../src/PresaleToken.sol";
import {TestStablecoin} from "../src/demo/TestStablecoin.sol";
import {MockAggregator} from "../test/mocks/MockAggregator.sol";

/// @notice Deploys the full demo (sale token, test stablecoins, presale) on Anvil or Sepolia
///         and writes the addresses to frontend/src/deployments/<chainId>.json.
/// @dev Local:   forge script script/DeployDemo.s.sol --rpc-url http://127.0.0.1:8545 --private-key <anvil-key> --broadcast
///      Sepolia: forge script script/DeployDemo.s.sol --rpc-url $SEPOLIA_RPC_URL --account <keystore> --broadcast --verify
contract DeployDemo is Script {
    uint256 internal constant ANVIL_CHAIN_ID = 31337;
    uint256 internal constant SEPOLIA_CHAIN_ID = 11155111;
    address internal constant SEPOLIA_ETH_USD_FEED = 0x694AA1769357215DE4FAC081bf1f309aDC325306;

    uint256 internal constant TOTAL_SUPPLY = 100_000_000e18;
    uint256 internal constant MAX_SELLING = 30_000_000e18;

    struct Deployment {
        address presale;
        address saleToken;
        address usdt;
        address usdc;
        address dataFeed;
        uint256 startBlock;
    }

    function run() external returns (Deployment memory d) {
        uint256 phaseDuration = vm.envOr("PHASE_DURATION", uint256(30 days));
        uint256 start = vm.envOr("STARTING_TIME", block.timestamp);
        uint256 end = start + 3 * phaseDuration;

        d.startBlock = block.number;

        vm.startBroadcast();
        (, address deployer,) = vm.readCallers();

        uint256 maxPriceAge;
        if (block.chainid == ANVIL_CHAIN_ID) {
            d.dataFeed = address(new MockAggregator(3000e8));
            maxPriceAge = 365 days; // the local mock is never updated
        } else if (block.chainid == SEPOLIA_CHAIN_ID) {
            d.dataFeed = SEPOLIA_ETH_USD_FEED;
            // Testnet feeds may update less often than mainnet ones (mainnet ETH/USD: 3600s heartbeat)
            maxPriceAge = vm.envOr("MAX_PRICE_AGE", uint256(1 days));
        } else {
            revert("Unsupported chain");
        }

        PresaleToken saleToken = new PresaleToken(deployer, TOTAL_SUPPLY);
        d.saleToken = address(saleToken);
        d.usdt = address(new TestStablecoin("Test Tether USD", "tUSDT", 6));
        d.usdc = address(new TestStablecoin("Test USD Coin", "tUSDC", 6));

        uint256[3][3] memory phases;
        phases[0] = [uint256(10_000_000e18), 5e5, start + phaseDuration]; // 0.005 USD
        phases[1] = [uint256(20_000_000e18), 1e6, start + 2 * phaseDuration]; // 0.01 USD
        phases[2] = [uint256(30_000_000e18), 2e6, end]; // 0.02 USD

        // The constructor pulls MAX_SELLING sale tokens from the deployer. The approve below uses the
        // current nonce, so the presale is deployed with the next one: approve that future address.
        address predicted = vm.computeCreateAddress(deployer, vm.getNonce(deployer) + 1);
        saleToken.approve(predicted, MAX_SELLING);

        Presale presale = new Presale(
            Presale.PresaleConfig({
                saleToken: d.saleToken,
                usdt: d.usdt,
                usdc: d.usdc,
                fundsReceiver: deployer,
                dataFeed: d.dataFeed,
                maxSellingAmount: MAX_SELLING,
                startingTime: start,
                endingTime: end,
                maxPriceAge: maxPriceAge,
                phases: phases
            })
        );
        d.presale = address(presale);
        require(d.presale == predicted, "Unexpected presale address");

        vm.stopBroadcast();

        _writeDeployment(d);
        console.log("Presale deployed at", d.presale);
    }

    function _writeDeployment(Deployment memory d) internal {
        string memory key = "deployment";
        vm.serializeUint(key, "chainId", block.chainid);
        vm.serializeAddress(key, "presale", d.presale);
        vm.serializeAddress(key, "saleToken", d.saleToken);
        vm.serializeAddress(key, "usdt", d.usdt);
        vm.serializeAddress(key, "usdc", d.usdc);
        vm.serializeAddress(key, "dataFeed", d.dataFeed);
        string memory json = vm.serializeUint(key, "startBlock", d.startBlock);

        string memory path = string.concat("frontend/src/deployments/", vm.toString(block.chainid), ".json");
        vm.writeJson(json, path);
    }
}
