// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "../interfaces/IOracle.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

interface IHebeswapPair {
    function getReserves() external view returns (uint112 reserve0, uint112 reserve1, uint32 blockTimestampLast);
    function token0() external view returns (address);
    function token1() external view returns (address);
}

interface IERC20Extended is IERC20 {
    function decimals() external view returns (uint8);
}

contract HebeswapOracle is IOracle {
    IHebeswapPair public immutable pair;
    address public immutable baseToken;
    address public immutable quoteToken;
    bool public immutable token0IsBase;
    uint8 public immutable baseDecimals;
    uint8 public immutable quoteDecimals;

    error InvalidPair();
    error InvalidTokens();

    constructor(address _pair, address _baseToken, address _quoteToken) {
        if (_pair == address(0)) revert InvalidPair();
        if (_baseToken == address(0) || _quoteToken == address(0)) revert InvalidTokens();

        pair = IHebeswapPair(_pair);
        baseToken = _baseToken;
        quoteToken = _quoteToken;

        address token0 = pair.token0();
        address token1 = pair.token1();

        if (token0 == _baseToken && token1 == _quoteToken) {
            token0IsBase = true;
        } else if (token0 == _quoteToken && token1 == _baseToken) {
            token0IsBase = false;
        } else {
            revert InvalidTokens();
        }

        baseDecimals = IERC20Extended(_baseToken).decimals();
        quoteDecimals = IERC20Extended(_quoteToken).decimals();
    }

    function getLatestPrice() external view override returns (uint256) {
        return _calculateCurrentPrice();
    }

    function getCurrentReserves()
        external
        view
        returns (uint112 baseReserve, uint112 quoteReserve, uint32 blockTimestampLast, uint256 price)
    {
        (uint112 reserve0, uint112 reserve1, uint32 timestamp) = pair.getReserves();

        if (token0IsBase) {
            baseReserve = reserve0;
            quoteReserve = reserve1;
        } else {
            baseReserve = reserve1;
            quoteReserve = reserve0;
        }

        blockTimestampLast = timestamp;
        price = _calculatePriceFromReserves(baseReserve, quoteReserve);
    }

    function _calculateCurrentPrice() internal view returns (uint256) {
        (uint112 reserve0, uint112 reserve1,) = pair.getReserves();

        uint112 baseReserve;
        uint112 quoteReserve;

        if (token0IsBase) {
            baseReserve = reserve0;
            quoteReserve = reserve1;
        } else {
            baseReserve = reserve1;
            quoteReserve = reserve0;
        }

        return _calculatePriceFromReserves(baseReserve, quoteReserve);
    }

    function _calculatePriceFromReserves(uint112 baseReserve, uint112 quoteReserve) internal view returns (uint256) {
        // TODO: Check this corner case - when reserves are zero
        if (baseReserve == 0 || quoteReserve == 0) {
            return 0;
        }

        uint256 numerator = uint256(quoteReserve) * (10 ** (18 + baseDecimals));
        uint256 denominator = uint256(baseReserve) * (10 ** quoteDecimals);

        return numerator / denominator;
    }
}
