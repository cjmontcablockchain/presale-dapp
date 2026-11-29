// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {Presale} from "../src/Presale.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {MockAggregator} from "./mocks/MockAggregator.sol";

contract PresaleTest is Test {
    Presale internal presale;
    MockERC20 internal saleToken;
    MockERC20 internal usdt;
    MockERC20 internal usdc;
    MockAggregator internal feed;

    address internal owner = makeAddr("owner");
    address internal receiver = makeAddr("receiver");
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    int256 internal constant ETH_PRICE = 2000e8; // 2000 USD, Chainlink 8 decimals
    uint256 internal constant MAX_SELLING = 30_000_000e18;
    uint256 internal constant MAX_PRICE_AGE = 4500;

    // Phase prices in USD with 8 decimals
    uint256 internal constant PRICE_0 = 5e5; // 0.005 USD
    uint256 internal constant PRICE_1 = 1e6; // 0.01 USD
    uint256 internal constant PRICE_2 = 2e6; // 0.02 USD

    uint256 internal startingTime;
    uint256 internal endingTime;

    event TokenBuy(address indexed user, address indexed paymentToken, uint256 amountPaid, uint256 tokensBought);
    event TokenClaim(address indexed user, uint256 amount);
    event PhaseChanged(uint256 indexed newPhase);
    event BlacklistUpdated(address indexed user, bool isBlacklisted);

    function setUp() public {
        vm.warp(1_700_000_000);
        startingTime = block.timestamp + 1 days;
        endingTime = startingTime + 30 days;

        saleToken = new MockERC20("Sale Token", "SALE", 18);
        usdt = new MockERC20("Tether USD", "USDT", 6);
        usdc = new MockERC20("USD Coin", "USDC", 6);
        feed = new MockAggregator(ETH_PRICE);

        presale = _deployPresale(owner, _config());
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    function _phases() internal view returns (uint256[3][3] memory p) {
        p[0] = [uint256(10_000_000e18), PRICE_0, startingTime + 10 days];
        p[1] = [uint256(20_000_000e18), PRICE_1, startingTime + 20 days];
        p[2] = [uint256(30_000_000e18), PRICE_2, endingTime];
    }

    function _startPresale() internal {
        vm.warp(startingTime);
        feed.setAnswer(ETH_PRICE); // keep the oracle fresh after warping
    }

    function _buyStable(address user, MockERC20 token, uint256 amount) internal {
        token.mint(user, amount);
        vm.startPrank(user);
        token.approve(address(presale), amount);
        presale.buyWithStable(address(token), amount);
        vm.stopPrank();
    }

    /// @dev The constructor pulls `maxSellingAmount` sale tokens from the deployer, so the deployer
    ///      must approve the contract's address before it exists. CREATE addresses depend only on
    ///      the deployer and its nonce, so the address can be computed in advance.
    ///      The allowance is set with `approveFrom` instead of a pranked `approve` call: whether a
    ///      pranked call bumps the deployer's nonce differs between Foundry versions.
    function _deployPresale(address deployer, Presale.PresaleConfig memory config) internal returns (Presale p) {
        MockERC20(config.saleToken).mint(deployer, config.maxSellingAmount);
        address predicted = vm.computeCreateAddress(deployer, vm.getNonce(deployer));
        MockERC20(config.saleToken).approveFrom(deployer, predicted, config.maxSellingAmount);

        vm.prank(deployer);
        p = new Presale(config);

        assertEq(address(p), predicted);
    }

    function _config() internal view returns (Presale.PresaleConfig memory) {
        return Presale.PresaleConfig({
            saleToken: address(saleToken),
            usdt: address(usdt),
            usdc: address(usdc),
            fundsReceiver: receiver,
            dataFeed: address(feed),
            maxSellingAmount: MAX_SELLING,
            startingTime: startingTime,
            endingTime: endingTime,
            maxPriceAge: MAX_PRICE_AGE,
            phases: _phases()
        });
    }

    // ------------------------------------------------------------------
    // Constructor
    // ------------------------------------------------------------------

    function test_Constructor_SetsState() public view {
        assertEq(presale.owner(), owner);
        assertEq(presale.saleTokenAddress(), address(saleToken));
        assertEq(presale.fundsReceiverAddress(), receiver);
        assertEq(presale.maxSellingAmount(), MAX_SELLING);
        assertEq(presale.maxPriceAge(), MAX_PRICE_AGE);
        assertEq(presale.phases(1, 1), PRICE_1);
        assertEq(presale.currentPhase(), 0);
    }

    function test_Constructor_PullsSaleTokens() public view {
        assertEq(saleToken.balanceOf(address(presale)), MAX_SELLING);
        assertEq(saleToken.balanceOf(owner), 0);
    }

    function test_Constructor_RevertsWithoutApproval() public {
        saleToken.mint(owner, MAX_SELLING);
        vm.prank(owner);
        vm.expectRevert();
        new Presale(_config());
    }

    function test_Constructor_RevertsOnZeroAddress() public {
        Presale.PresaleConfig memory config = _config();
        config.saleToken = address(0);
        vm.expectRevert(Presale.ZeroAddress.selector);
        new Presale(config);
    }

    function test_Constructor_RevertsOnInvalidTimes() public {
        Presale.PresaleConfig memory config = _config();
        config.startingTime = endingTime;
        config.endingTime = startingTime;
        vm.expectRevert(Presale.InvalidPresaleTimes.selector);
        new Presale(config);
    }

    function test_Constructor_RevertsOnZeroPhasePrice() public {
        Presale.PresaleConfig memory config = _config();
        config.phases[2][1] = 0;
        vm.expectRevert(Presale.InvalidPhaseConfig.selector);
        new Presale(config);
    }

    // ------------------------------------------------------------------
    // buyWithStable
    // ------------------------------------------------------------------

    function test_BuyWithStable_Usdt() public {
        _startPresale();
        uint256 amount = 100e6; // 100 USDT
        uint256 expected = 20_000e18; // 100 USD / 0.005

        usdt.mint(alice, amount);
        vm.startPrank(alice);
        usdt.approve(address(presale), amount);
        vm.expectEmit(address(presale));
        emit TokenBuy(alice, address(usdt), amount, expected);
        presale.buyWithStable(address(usdt), amount);
        vm.stopPrank();

        assertEq(presale.userTokenBalance(alice), expected);
        assertEq(presale.totalSold(), expected);
        assertEq(usdt.balanceOf(receiver), amount);
        assertEq(usdt.balanceOf(address(presale)), 0);
    }

    function test_BuyWithStable_Usdc() public {
        _startPresale();
        _buyStable(alice, usdc, 50e6);
        assertEq(presale.userTokenBalance(alice), 10_000e18);
        assertEq(usdc.balanceOf(receiver), 50e6);
    }

    function test_BuyWithStable_EighteenDecimalStable() public {
        MockERC20 dai = new MockERC20("Dai", "DAI", 18);
        Presale.PresaleConfig memory config = _config();
        config.usdt = address(dai);
        Presale p = _deployPresale(owner, config);
        _startPresale();

        dai.mint(alice, 100e18);
        vm.startPrank(alice);
        dai.approve(address(p), 100e18);
        p.buyWithStable(address(dai), 100e18);
        vm.stopPrank();

        assertEq(p.userTokenBalance(alice), 20_000e18);
    }

    function test_BuyWithStable_AccumulatesTotalSold() public {
        _startPresale();
        _buyStable(alice, usdt, 100e6);
        _buyStable(bob, usdc, 100e6);
        assertEq(presale.totalSold(), 40_000e18);
    }

    function test_BuyWithStable_RevertsOnIncorrectToken() public {
        _startPresale();
        MockERC20 other = new MockERC20("Other", "OTH", 6);
        vm.prank(alice);
        vm.expectRevert(Presale.IncorrectToken.selector);
        presale.buyWithStable(address(other), 100e6);
    }

    function test_BuyWithStable_RevertsBeforeStart() public {
        vm.prank(alice);
        vm.expectRevert(Presale.PresaleNotStarted.selector);
        presale.buyWithStable(address(usdt), 100e6);
    }

    function test_BuyWithStable_RevertsAfterEnd() public {
        vm.warp(endingTime + 1);
        vm.prank(alice);
        vm.expectRevert(Presale.PresaleEnded.selector);
        presale.buyWithStable(address(usdt), 100e6);
    }

    function test_BuyWithStable_RevertsWhenBlacklisted() public {
        _startPresale();
        vm.prank(owner);
        presale.blackList(alice);

        vm.prank(alice);
        vm.expectRevert(Presale.Blacklisted.selector);
        presale.buyWithStable(address(usdt), 100e6);
    }

    function test_BuyWithStable_RevertsOnZeroAmount() public {
        _startPresale();
        vm.prank(alice);
        vm.expectRevert(Presale.ZeroAmount.selector);
        presale.buyWithStable(address(usdt), 0);
    }

    function test_BuyWithStable_RevertsWhenSoldOut() public {
        _startPresale();
        // Move straight to the last phase (0.02 USD) and try to buy more than the cap
        vm.warp(startingTime + 20 days);
        uint256 amount = 600_001e6; // 600,001 USD / 0.02 = 30,000,050 tokens > 30M cap
        usdt.mint(alice, amount);
        vm.startPrank(alice);
        usdt.approve(address(presale), amount);
        vm.expectRevert(Presale.SoldOut.selector);
        presale.buyWithStable(address(usdt), amount);
        vm.stopPrank();
    }

    // ------------------------------------------------------------------
    // buyWithEther
    // ------------------------------------------------------------------

    function test_BuyWithEther() public {
        _startPresale();
        vm.deal(alice, 1 ether);
        uint256 expected = 400_000e18; // 2000 USD / 0.005

        vm.prank(alice);
        vm.expectEmit(address(presale));
        emit TokenBuy(alice, address(0), 1 ether, expected);
        presale.buyWithEther{value: 1 ether}();

        assertEq(presale.userTokenBalance(alice), expected);
        assertEq(receiver.balance, 1 ether);
        assertEq(address(presale).balance, 0);
    }

    function test_BuyWithEther_RevertsOnStalePrice() public {
        _startPresale();
        vm.warp(block.timestamp + MAX_PRICE_AGE + 1);
        vm.deal(alice, 1 ether);

        vm.prank(alice);
        vm.expectRevert(Presale.StalePrice.selector);
        presale.buyWithEther{value: 1 ether}();
    }

    function test_BuyWithEther_RevertsOnNonPositivePrice() public {
        _startPresale();
        feed.setAnswer(-1);
        vm.deal(alice, 1 ether);

        vm.prank(alice);
        vm.expectRevert(Presale.InvalidPrice.selector);
        presale.buyWithEther{value: 1 ether}();
    }

    function test_BuyWithEther_RevertsOnZeroValue() public {
        _startPresale();
        vm.prank(alice);
        vm.expectRevert(Presale.ZeroAmount.selector);
        presale.buyWithEther{value: 0}();
    }

    function test_BuyWithEther_RevertsWhenReceiverRejectsEth() public {
        Presale.PresaleConfig memory config = _config();
        config.fundsReceiver = address(saleToken); // a contract without receive()
        Presale p = _deployPresale(owner, config);
        _startPresale();
        vm.deal(alice, 1 ether);

        vm.prank(alice);
        vm.expectRevert(Presale.TransferFailed.selector);
        p.buyWithEther{value: 1 ether}();
    }

    // ------------------------------------------------------------------
    // Phases
    // ------------------------------------------------------------------

    function test_Phase_AdvancesWhenTokenLimitReached() public {
        _startPresale();
        // 50,000 USD at 0.005 = exactly 10M tokens = phase 0 limit
        _buyStable(alice, usdt, 50_000e6);
        assertEq(presale.currentPhase(), 0);

        // Next purchase is priced at phase 1 (0.01 USD)
        usdt.mint(bob, 100e6);
        vm.startPrank(bob);
        usdt.approve(address(presale), 100e6);
        vm.expectEmit(address(presale));
        emit PhaseChanged(1);
        presale.buyWithStable(address(usdt), 100e6);
        vm.stopPrank();

        assertEq(presale.currentPhase(), 1);
        assertEq(presale.userTokenBalance(bob), 10_000e18);
    }

    function test_Phase_AdvancesWhenTimeReached() public {
        _startPresale();
        vm.warp(startingTime + 10 days);
        _buyStable(alice, usdt, 100e6);

        assertEq(presale.currentPhase(), 1);
        assertEq(presale.userTokenBalance(alice), 10_000e18);
    }

    function test_Phase_SkipsSeveralPhasesAtOnce() public {
        _startPresale();
        vm.warp(startingTime + 25 days);
        _buyStable(alice, usdt, 100e6);

        assertEq(presale.currentPhase(), 2);
        assertEq(presale.userTokenBalance(alice), 5_000e18);
    }

    function test_Phase_NeverExceedsLastPhase() public {
        _startPresale();
        vm.warp(endingTime);
        _buyStable(alice, usdt, 100e6);
        assertEq(presale.currentPhase(), 2);
    }

    // ------------------------------------------------------------------
    // claim
    // ------------------------------------------------------------------

    function test_Claim() public {
        _startPresale();
        _buyStable(alice, usdt, 100e6);

        vm.warp(endingTime + 1);
        vm.prank(alice);
        vm.expectEmit(address(presale));
        emit TokenClaim(alice, 20_000e18);
        presale.claim();

        assertEq(saleToken.balanceOf(alice), 20_000e18);
        assertEq(presale.userTokenBalance(alice), 0);
        assertEq(presale.totalClaimed(), 20_000e18);
    }

    function test_Claim_RevertsBeforeEnd() public {
        _startPresale();
        _buyStable(alice, usdt, 100e6);

        vm.prank(alice);
        vm.expectRevert(Presale.PresaleNotEnded.selector);
        presale.claim();
    }

    function test_Claim_RevertsOnSecondClaim() public {
        _startPresale();
        _buyStable(alice, usdt, 100e6);
        vm.warp(endingTime + 1);

        vm.startPrank(alice);
        presale.claim();
        vm.expectRevert(Presale.NothingToClaim.selector);
        presale.claim();
        vm.stopPrank();
    }

    // ------------------------------------------------------------------
    // Admin
    // ------------------------------------------------------------------

    function test_Blacklist_AddAndRemove() public {
        vm.startPrank(owner);
        vm.expectEmit(address(presale));
        emit BlacklistUpdated(alice, true);
        presale.blackList(alice);
        assertTrue(presale.isBlackListed(alice));

        presale.removeBlacklist(alice);
        assertFalse(presale.isBlackListed(alice));
        vm.stopPrank();
    }

    function test_Blacklist_OnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        presale.blackList(bob);
    }

    function test_EmergencyERC20Withdraw_CannotTakeOwedSaleTokens() public {
        _startPresale();
        _buyStable(alice, usdt, 100e6); // 20,000 tokens owed to alice

        uint256 excess = MAX_SELLING - 20_000e18;
        vm.startPrank(owner);
        vm.expectRevert(Presale.InsufficientExcessTokens.selector);
        presale.emergencyERC20Withdraw(address(saleToken), excess + 1);

        presale.emergencyERC20Withdraw(address(saleToken), excess);
        vm.stopPrank();

        assertEq(saleToken.balanceOf(address(presale)), 20_000e18);

        // Alice can still claim everything she bought
        vm.warp(endingTime + 1);
        vm.prank(alice);
        presale.claim();
        assertEq(saleToken.balanceOf(alice), 20_000e18);
    }

    function test_EmergencyERC20Withdraw_OtherTokens() public {
        usdt.mint(address(presale), 1_000e6);
        vm.prank(owner);
        presale.emergencyERC20Withdraw(address(usdt), 1_000e6);
        assertEq(usdt.balanceOf(owner), 1_000e6);
    }

    function test_EmergencyERC20Withdraw_OnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        presale.emergencyERC20Withdraw(address(usdt), 1);
    }

    function test_EmergencyETHWithdraw() public {
        vm.deal(address(presale), 2 ether); // e.g. ETH force-sent via selfdestruct
        vm.prank(owner);
        presale.emergencyETHWithdraw();
        assertEq(owner.balance, 2 ether);
    }

    // ------------------------------------------------------------------
    // Fuzz
    // ------------------------------------------------------------------

    function testFuzz_BuyWithStable_PricesCorrectly(uint256 amount) public {
        // 1 USDT unit up to 40,000 USD keeps the purchase inside phase 0
        amount = bound(amount, 1, 40_000e6);
        _startPresale();
        _buyStable(alice, usdt, amount);

        assertEq(presale.userTokenBalance(alice), amount * 1e12 * 1e8 / PRICE_0);
        assertEq(usdt.balanceOf(receiver), amount);
    }

    function testFuzz_BuyWithEther_PricesCorrectly(uint256 value, uint256 ethPrice) public {
        ethPrice = bound(ethPrice, 100e8, 100_000e8);
        value = bound(value, 1e12, 10 ether);
        _startPresale();
        // casting to int256 is safe because ethPrice is bounded to at most 100_000e8
        // forge-lint: disable-next-line(unsafe-typecast)
        feed.setAnswer(int256(ethPrice));
        vm.deal(alice, value);

        uint256 usdAmount = value * ethPrice * 1e10 / 1e18;
        uint256 expected = usdAmount * 1e8 / PRICE_0;
        vm.assume(expected <= MAX_SELLING);

        vm.prank(alice);
        presale.buyWithEther{value: value}();

        assertEq(presale.userTokenBalance(alice), expected);
        assertEq(receiver.balance, value);
    }

    function testFuzz_TotalSoldMatchesBalances(uint256 a, uint256 b, uint256 timeOffset) public {
        a = bound(a, 1e6, 100_000e6);
        b = bound(b, 1e6, 100_000e6);
        timeOffset = bound(timeOffset, 0, 30 days);
        _startPresale();

        _buyStable(alice, usdt, a);
        vm.warp(startingTime + timeOffset);
        _buyStable(bob, usdc, b);

        assertEq(presale.totalSold(), presale.userTokenBalance(alice) + presale.userTokenBalance(bob));
        assertLe(presale.totalSold(), MAX_SELLING);
        assertLe(presale.currentPhase(), 2);
    }
}
