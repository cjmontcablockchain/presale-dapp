// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title TestStablecoin
/// @notice Testnet-only stablecoin with a public faucet, so anyone can try the demo.
/// @dev Never deploy this on mainnet: anyone can mint.
contract TestStablecoin is ERC20 {
    uint8 private immutable _decimals;

    /// @notice Maximum amount that can be minted per faucet call, in whole tokens.
    uint256 public constant FAUCET_LIMIT = 10_000;

    error FaucetLimitExceeded();

    constructor(string memory name_, string memory symbol_, uint8 decimals_) ERC20(name_, symbol_) {
        _decimals = decimals_;
    }

    function decimals() public view override returns (uint8) {
        return _decimals;
    }

    /// @notice Mints test tokens to the caller.
    /// @param amount_ Amount in the token's smallest unit, at most FAUCET_LIMIT whole tokens
    function faucet(uint256 amount_) external {
        if (amount_ > FAUCET_LIMIT * 10 ** _decimals) revert FaucetLimitExceeded();
        _mint(msg.sender, amount_);
    }
}
