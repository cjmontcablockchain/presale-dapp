// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {PresaleToken} from "../src/PresaleToken.sol";
import {TestStablecoin} from "../src/demo/TestStablecoin.sol";

contract PresaleTokenTest is Test {
    function test_MintsFullSupplyToHolder() public {
        address holder = makeAddr("holder");
        PresaleToken token = new PresaleToken(holder, 100_000_000e18);

        assertEq(token.totalSupply(), 100_000_000e18);
        assertEq(token.balanceOf(holder), 100_000_000e18);
        assertEq(token.decimals(), 18);
        assertEq(token.symbol(), "PST");
    }
}

contract TestStablecoinTest is Test {
    TestStablecoin internal usdt;
    address internal alice = makeAddr("alice");

    function setUp() public {
        usdt = new TestStablecoin("Test Tether USD", "tUSDT", 6);
    }

    function test_Decimals() public view {
        assertEq(usdt.decimals(), 6);
    }

    function test_Faucet() public {
        vm.prank(alice);
        usdt.faucet(1_000e6);
        assertEq(usdt.balanceOf(alice), 1_000e6);
    }

    function test_Faucet_RevertsAboveLimit() public {
        vm.prank(alice);
        vm.expectRevert(TestStablecoin.FaucetLimitExceeded.selector);
        usdt.faucet(10_000e6 + 1);
    }

    function testFuzz_Faucet_UpToLimit(uint256 amount) public {
        amount = bound(amount, 0, 10_000e6);
        vm.prank(alice);
        usdt.faucet(amount);
        assertEq(usdt.balanceOf(alice), amount);
    }
}
