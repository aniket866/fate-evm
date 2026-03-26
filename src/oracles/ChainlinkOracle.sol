// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "../interfaces/IOracle.sol";
import "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

contract ChainlinkOracle is IOracle {
    AggregatorV3Interface public immutable priceFeed;
    uint8 public immutable feedDecimals;

    error InvalidPriceFeed();

    constructor(address _priceFeed) {
        if (_priceFeed == address(0)) revert InvalidPriceFeed();

        priceFeed = AggregatorV3Interface(_priceFeed);
        feedDecimals = priceFeed.decimals();
    }

    function getLatestPrice() external view override returns (uint256) {
        (, int256 price,,,) = priceFeed.latestRoundData();

        // TODO: Check this corner case - when price is zero or negative
        if (price <= 0) {
            return 0;
        }

        uint256 adjustedPrice = uint256(price);
        if (feedDecimals < 18) {
            adjustedPrice = adjustedPrice * (10 ** (18 - feedDecimals));
        } else if (feedDecimals > 18) {
            adjustedPrice = adjustedPrice / (10 ** (feedDecimals - 18));
        }

        return adjustedPrice;
    }

    function getLatestRoundData()
        external
        view
        returns (uint80 roundId, int256 price, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)
    {
        return priceFeed.latestRoundData();
    }
}
