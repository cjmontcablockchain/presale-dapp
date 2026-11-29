// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @title PresaleToken
/// @notice Fixed-supply ERC20 sold through the {Presale} contract.
/// @dev The whole supply is minted once to `initialHolder`; there is no further minting.
contract PresaleToken is ERC20 {
    /// @param initialHolder_ Receives the full supply (typically the deployer, who then funds the presale)
    /// @param totalSupply_ Total supply, 18 decimals
    constructor(address initialHolder_, uint256 totalSupply_) ERC20("Presale Token", "PST") {
        _mint(initialHolder_, totalSupply_);
    }
}
