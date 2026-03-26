// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

interface IOracle {
    function getLatestPrice() external view returns (uint256 price);
}
