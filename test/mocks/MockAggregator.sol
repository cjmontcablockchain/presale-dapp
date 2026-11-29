// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IAggregator} from "../../src/interfaces/IAggregator.sol";

contract MockAggregator is IAggregator {
    int256 public answer;
    uint256 public updatedAt;

    constructor(int256 answer_) {
        setAnswer(answer_);
    }

    function setAnswer(int256 answer_) public {
        answer = answer_;
        updatedAt = block.timestamp;
    }

    function setUpdatedAt(uint256 updatedAt_) external {
        updatedAt = updatedAt_;
    }

    function latestRoundData() external view returns (uint80, int256, uint256, uint256, uint80) {
        return (1, answer, updatedAt, updatedAt, 1);
    }
}
