// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Presale} from "../src/Presale.sol";
import {MockERC20} from "./mocks/MockERC20.sol";

/// @notice Runs against a mainnet fork with the real Chainlink feed, USDT and USDC.
/// @dev Skipped unless MAINNET_RPC_URL is set: `MAINNET_RPC_URL=<url> forge test --mc PresaleForkTest`
contract PresaleForkTest is Test {
    using SafeERC20 for IERC20;

    address internal constant ETH_USD_FEED = 0x5f4eC3Df9cbd43714FE2740f5E3616155c5b8419;
    address internal constant USDT = 0xdAC17F958D2ee523a2206206994597C13D831ec7;
    address internal constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;

    Presale internal presale;
    MockERC20 internal saleToken;
    address internal receiver = makeAddr("receiver");
    address internal alice = makeAddr("alice");

    function setUp() public {
        string memory rpc = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpc).length == 0) {
            vm.skip(true, "MAINNET_RPC_URL not set");
            return;
        }
        vm.createSelectFork(rpc);

        saleToken = new MockERC20("Sale Token", "SALE", 18);
        uint256[3][3] memory phases;
        phases[0] = [uint256(10_000_000e18), 5e5, block.timestamp + 10 days];
        phases[1] = [uint256(20_000_000e18), 1e6, block.timestamp + 20 days];
        phases[2] = [uint256(30_000_000e18), 2e6, block.timestamp + 30 days];

        // The constructor pulls the sale tokens, so approve the address the contract will be deployed at
        saleToken.mint(address(this), 30_000_000e18);
        saleToken.approve(vm.computeCreateAddress(address(this), vm.getNonce(address(this))), 30_000_000e18);

        presale = new Presale(
            Presale.PresaleConfig({
                saleToken: address(saleToken),
                usdt: USDT,
                usdc: USDC,
                fundsReceiver: receiver,
                dataFeed: ETH_USD_FEED,
                maxSellingAmount: 30_000_000e18,
                startingTime: block.timestamp,
                endingTime: block.timestamp + 30 days,
                maxPriceAge: 4500, // ETH/USD heartbeat on mainnet is 3600s, plus margin
                phases: phases
            })
        );
    }

    function testFork_EtherPriceIsSane() public view {
        uint256 price = presale.getEtherPrice();
        assertGt(price, 100e18);
        assertLt(price, 100_000e18);
    }

    function testFork_BuyWithEther() public {
        vm.deal(alice, 1 ether);
        uint256 expected = presale.getEtherPrice() * 1e8 / 5e5;

        vm.prank(alice);
        presale.buyWithEther{value: 1 ether}();

        assertEq(presale.userTokenBalance(alice), expected);
        assertEq(receiver.balance, 1 ether);
    }

    function testFork_BuyWithRealUsdc() public {
        deal(USDC, alice, 100e6);
        vm.startPrank(alice);
        IERC20(USDC).approve(address(presale), 100e6);
        presale.buyWithStable(USDC, 100e6);
        vm.stopPrank();

        assertEq(presale.userTokenBalance(alice), 20_000e18);
        assertEq(IERC20(USDC).balanceOf(receiver), 100e6);
    }

    /// @dev USDT's approve/transferFrom do not return a bool. SafeERC20 in the contract handles it;
    ///      the test uses forceApprove because a plain IERC20.approve call would revert on decoding.
    function testFork_BuyWithRealUsdt() public {
        deal(USDT, alice, 100e6, true);
        vm.startPrank(alice);
        IERC20(USDT).forceApprove(address(presale), 100e6);
        presale.buyWithStable(USDT, 100e6);
        vm.stopPrank();

        assertEq(presale.userTokenBalance(alice), 20_000e18);
        assertEq(IERC20(USDT).balanceOf(receiver), 100e6);
    }
}
