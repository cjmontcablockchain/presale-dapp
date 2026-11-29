// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Presale} from "../src/Presale.sol";

/// @notice Deploys Presale using the values in the environment (see .env.example).
///         The deployer must hold at least MAX_SELLING_AMOUNT sale tokens: the constructor pulls them.
/// @dev forge script script/DeployPresale.s.sol --rpc-url $RPC_URL --account <keystore> --broadcast --verify
contract DeployPresale is Script {
    function run() external returns (Presale presale) {
        Presale.PresaleConfig memory config = Presale.PresaleConfig({
            saleToken: vm.envAddress("SALE_TOKEN"),
            usdt: vm.envAddress("USDT"),
            usdc: vm.envAddress("USDC"),
            fundsReceiver: vm.envAddress("FUNDS_RECEIVER"),
            dataFeed: vm.envAddress("ETH_USD_FEED"),
            maxSellingAmount: vm.envUint("MAX_SELLING_AMOUNT"),
            startingTime: vm.envUint("STARTING_TIME"),
            endingTime: vm.envUint("ENDING_TIME"),
            maxPriceAge: vm.envUint("MAX_PRICE_AGE"),
            phases: _phases()
        });

        vm.startBroadcast();
        (, address deployer,) = vm.readCallers();

        // The approve uses the current nonce and the deployment the next one: approve that future address
        address predicted = vm.computeCreateAddress(deployer, vm.getNonce(deployer) + 1);
        require(IERC20(config.saleToken).approve(predicted, config.maxSellingAmount), "Approve failed");

        presale = new Presale(config);
        require(address(presale) == predicted, "Unexpected presale address");
        vm.stopBroadcast();

        console.log("Presale deployed at", address(presale));
    }

    function _phases() internal view returns (uint256[3][3] memory phases) {
        phases[0] = [vm.envUint("PHASE_0_LIMIT"), vm.envUint("PHASE_0_PRICE"), vm.envUint("PHASE_0_END")];
        phases[1] = [vm.envUint("PHASE_1_LIMIT"), vm.envUint("PHASE_1_PRICE"), vm.envUint("PHASE_1_END")];
        phases[2] = [vm.envUint("PHASE_2_LIMIT"), vm.envUint("PHASE_2_PRICE"), vm.envUint("ENDING_TIME")];
    }
}
