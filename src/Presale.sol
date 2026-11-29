// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IAggregator} from "./interfaces/IAggregator.sol";

/// @title Presale
/// @notice Multi-phase token presale accepting ETH, USDT and USDC.
/// @dev Purchased tokens are recorded on-chain and can be claimed once the presale has ended.
///      Each phase is defined as `[tokenLimit, price, endTime]`:
///        - tokenLimit: cumulative `totalSold` (18 decimals) at which the next phase starts
///        - price:      USD price per token with 8 decimals (e.g. 5e5 = 0.005 USD)
///        - endTime:    timestamp at which the next phase starts, even if tokenLimit was not reached
contract Presale is Ownable {
    using SafeERC20 for IERC20;

    uint256 public constant PHASES = 3;
    uint256 private constant PRICE_DECIMALS = 1e8;

    address public immutable saleTokenAddress;
    address public immutable usdtAddress;
    address public immutable usdcAddress;
    address public immutable fundsReceiverAddress;
    address public immutable dataFeedAddress;
    uint256 public immutable maxSellingAmount;
    uint256 public immutable startingTime;
    uint256 public immutable endingTime;
    /// @notice Maximum age in seconds accepted for the Chainlink ETH/USD price.
    uint256 public immutable maxPriceAge;

    uint256[3][PHASES] public phases;

    uint256 public totalSold;
    uint256 public totalClaimed;
    uint256 public currentPhase;
    mapping(address => bool) public isBlackListed;
    mapping(address => uint256) public userTokenBalance;

    event TokenBuy(address indexed user, address indexed paymentToken, uint256 amountPaid, uint256 tokensBought);
    event TokenClaim(address indexed user, uint256 amount);
    event PhaseChanged(uint256 indexed newPhase);
    event BlacklistUpdated(address indexed user, bool isBlacklisted);

    error ZeroAddress();
    error InvalidPresaleTimes();
    error InvalidPhaseConfig();
    error Blacklisted();
    error PresaleNotStarted();
    error PresaleEnded();
    error PresaleNotEnded();
    error IncorrectToken();
    error ZeroAmount();
    error SoldOut();
    error NothingToClaim();
    error StalePrice();
    error InvalidPrice();
    error TransferFailed();
    error InsufficientExcessTokens();

    /// @notice Deployment parameters.
    /// @param saleToken Token being sold. The constructor pulls `maxSellingAmount` of it from the deployer,
    ///        who must approve this contract's (precomputed) address beforehand
    /// @param usdt USDT token address
    /// @param usdc USDC token address
    /// @param fundsReceiver Address that receives every payment
    /// @param dataFeed Chainlink ETH/USD price feed
    /// @param maxSellingAmount Maximum amount of tokens that can be sold (18 decimals)
    /// @param startingTime Presale start timestamp
    /// @param endingTime Presale end timestamp (claims open after it)
    /// @param maxPriceAge Maximum accepted age of the oracle price, in seconds
    /// @param phases Phase configuration, see contract docs
    struct PresaleConfig {
        address saleToken;
        address usdt;
        address usdc;
        address fundsReceiver;
        address dataFeed;
        uint256 maxSellingAmount;
        uint256 startingTime;
        uint256 endingTime;
        uint256 maxPriceAge;
        uint256[3][PHASES] phases;
    }

    /// @param config_ Deployment parameters, see {PresaleConfig}
    constructor(PresaleConfig memory config_) Ownable(msg.sender) {
        if (
            config_.saleToken == address(0) || config_.usdt == address(0) || config_.usdc == address(0)
                || config_.fundsReceiver == address(0) || config_.dataFeed == address(0)
        ) revert ZeroAddress();
        if (config_.endingTime <= config_.startingTime) revert InvalidPresaleTimes();
        for (uint256 i = 0; i < PHASES; i++) {
            if (config_.phases[i][1] == 0) revert InvalidPhaseConfig();
        }

        saleTokenAddress = config_.saleToken;
        usdtAddress = config_.usdt;
        usdcAddress = config_.usdc;
        fundsReceiverAddress = config_.fundsReceiver;
        dataFeedAddress = config_.dataFeed;
        maxSellingAmount = config_.maxSellingAmount;
        startingTime = config_.startingTime;
        endingTime = config_.endingTime;
        maxPriceAge = config_.maxPriceAge;
        phases = config_.phases;

        IERC20(saleTokenAddress).safeTransferFrom(msg.sender, address(this), maxSellingAmount);
    }

    // ------------------------------------------------------------------
    // Admin
    // ------------------------------------------------------------------

    /// @notice Blocks a user from buying.
    /// @param user_ The address to blacklist
    function blackList(address user_) external onlyOwner {
        isBlackListed[user_] = true;
        emit BlacklistUpdated(user_, true);
    }

    /// @notice Removes a user from the blacklist.
    /// @param user_ The address to remove from the blacklist
    function removeBlacklist(address user_) external onlyOwner {
        isBlackListed[user_] = false;
        emit BlacklistUpdated(user_, false);
    }

    /// @notice Recovers ERC20 tokens sent to this contract.
    /// @dev Sale tokens owed to buyers cannot be withdrawn: only the excess over
    ///      `totalSold - totalClaimed` is recoverable.
    /// @param tokenAddress_ Token to recover
    /// @param amount_ Amount to recover
    function emergencyERC20Withdraw(address tokenAddress_, uint256 amount_) external onlyOwner {
        if (tokenAddress_ == saleTokenAddress) {
            uint256 owed = totalSold - totalClaimed;
            uint256 balance = IERC20(tokenAddress_).balanceOf(address(this));
            if (balance < owed || amount_ > balance - owed) revert InsufficientExcessTokens();
        }
        IERC20(tokenAddress_).safeTransfer(msg.sender, amount_);
    }

    /// @notice Recovers ETH held by this contract (payments are forwarded, so this is only for stray ETH).
    function emergencyETHWithdraw() external onlyOwner {
        (bool success,) = msg.sender.call{value: address(this).balance}("");
        if (!success) revert TransferFailed();
    }

    // ------------------------------------------------------------------
    // Buying
    // ------------------------------------------------------------------

    /// @notice Buys tokens paying with USDT or USDC.
    /// @param tokenUsedToBuy_ USDT or USDC address
    /// @param amount_ Amount of stablecoin to pay, in the stablecoin's own decimals
    function buyWithStable(address tokenUsedToBuy_, uint256 amount_) external {
        if (tokenUsedToBuy_ != usdtAddress && tokenUsedToBuy_ != usdcAddress) revert IncorrectToken();
        _checkCanBuy(amount_);

        // Normalize the payment to 18 decimals (USD value, since 1 stable = 1 USD)
        uint256 usdAmount = amount_ * 10 ** (18 - IERC20Metadata(tokenUsedToBuy_).decimals());
        uint256 tokenAmountToReceive = _registerPurchase(usdAmount);

        IERC20(tokenUsedToBuy_).safeTransferFrom(msg.sender, fundsReceiverAddress, amount_);

        emit TokenBuy(msg.sender, tokenUsedToBuy_, amount_, tokenAmountToReceive);
    }

    /// @notice Buys tokens paying with ETH. The ETH/USD rate comes from Chainlink.
    function buyWithEther() external payable {
        _checkCanBuy(msg.value);

        uint256 usdAmount = msg.value * getEtherPrice() / 1e18;
        uint256 tokenAmountToReceive = _registerPurchase(usdAmount);

        (bool success,) = fundsReceiverAddress.call{value: msg.value}("");
        if (!success) revert TransferFailed();

        emit TokenBuy(msg.sender, address(0), msg.value, tokenAmountToReceive);
    }

    /// @notice Claims all purchased tokens once the presale has ended.
    function claim() external {
        // Dates are on a scale of days: the validator's few seconds of drift do not matter
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp <= endingTime) revert PresaleNotEnded();

        uint256 amount = userTokenBalance[msg.sender];
        if (amount == 0) revert NothingToClaim();

        delete userTokenBalance[msg.sender];
        totalClaimed += amount;

        IERC20(saleTokenAddress).safeTransfer(msg.sender, amount);

        emit TokenClaim(msg.sender, amount);
    }

    // ------------------------------------------------------------------
    // Views
    // ------------------------------------------------------------------

    /// @notice Current ETH price in USD with 18 decimals.
    function getEtherPrice() public view returns (uint256) {
        (, int256 price,, uint256 updatedAt,) = IAggregator(dataFeedAddress).latestRoundData();
        // Allowed age is in the order of an hour: a few seconds of drift do not matter
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp - updatedAt > maxPriceAge) revert StalePrice();
        if (price <= 0) revert InvalidPrice();
        // casting to 'uint256' is safe because price > 0 is checked above
        // forge-lint: disable-next-line(unsafe-typecast)
        return uint256(price) * 1e10; // Chainlink ETH/USD has 8 decimals -> 18
    }

    // ------------------------------------------------------------------
    // Internal
    // ------------------------------------------------------------------

    function _checkCanBuy(uint256 amount_) private view {
        if (isBlackListed[msg.sender]) revert Blacklisted();
        // Dates are on a scale of days: the validator's few seconds of drift do not matter
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp < startingTime) revert PresaleNotStarted();
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp > endingTime) revert PresaleEnded();
        if (amount_ == 0) revert ZeroAmount();
    }

    /// @dev Advances the phase if needed, prices the purchase at the current phase and books it.
    /// @param usdAmount_ USD value paid, 18 decimals
    /// @return tokenAmount Tokens bought, 18 decimals
    function _registerPurchase(uint256 usdAmount_) private returns (uint256 tokenAmount) {
        _updatePhase();

        tokenAmount = usdAmount_ * PRICE_DECIMALS / phases[currentPhase][1];
        if (tokenAmount == 0) revert ZeroAmount();

        totalSold += tokenAmount;
        if (totalSold > maxSellingAmount) revert SoldOut();

        userTokenBalance[msg.sender] += tokenAmount;
    }

    /// @dev Moves forward through every phase whose token limit or end time has been reached.
    function _updatePhase() private {
        uint256 phase = currentPhase;
        // forge-lint: disable-next-line(block-timestamp)
        while (phase < PHASES - 1 && (totalSold >= phases[phase][0] || block.timestamp >= phases[phase][2])) {
            phase++;
        }
        if (phase != currentPhase) {
            currentPhase = phase;
            emit PhaseChanged(phase);
        }
    }
}
