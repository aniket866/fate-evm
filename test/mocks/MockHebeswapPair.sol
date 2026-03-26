// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

/**
 * @title MockHebeswapPair
 * @dev Mock implementation of Hebeswap pair for testing
 */
contract MockHebeswapPair {
    address public token0;
    address public token1;

    uint112 private reserve0;
    uint112 private reserve1;
    uint32 private blockTimestampLast;

    event Sync(uint112 reserve0, uint112 reserve1);
    event ReservesUpdated(uint112 newReserve0, uint112 newReserve1);

    constructor(address _token0, address _token1) {
        token0 = _token0;
        token1 = _token1;
        blockTimestampLast = uint32(block.timestamp);
    }

    function getReserves() external view returns (uint112 _reserve0, uint112 _reserve1, uint32 _blockTimestampLast) {
        _reserve0 = reserve0;
        _reserve1 = reserve1;
        _blockTimestampLast = blockTimestampLast;
    }

    function setReserves(uint112 _reserve0, uint112 _reserve1) external {
        reserve0 = _reserve0;
        reserve1 = _reserve1;
        blockTimestampLast = uint32(block.timestamp);

        emit Sync(reserve0, reserve1);
        emit ReservesUpdated(_reserve0, _reserve1);
    }

    function updateTimestamp(uint32 _timestamp) external {
        blockTimestampLast = _timestamp;
    }

    // Helper function to set price by calculating reserves
    function setPriceByRatio(uint256 token0Amount, uint256 token1Amount) external {
        reserve0 = uint112(token0Amount);
        reserve1 = uint112(token1Amount);
        blockTimestampLast = uint32(block.timestamp);

        emit Sync(reserve0, reserve1);
        emit ReservesUpdated(reserve0, reserve1);
    }
}
