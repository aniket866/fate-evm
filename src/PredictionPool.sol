// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "./Coin.sol";
import "./interfaces/IOracle.sol";

contract PredictionPool is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    uint256 public constant DENOMINATOR = 100000;

    string public poolName;
    IERC20 public immutable baseToken;
    Coin public immutable bullCoin;
    Coin public immutable bearCoin;
    address public immutable vaultCreator;
    uint256 public immutable mintFee;
    uint256 public immutable burnFee;
    uint256 public immutable creatorFee;
    uint256 public immutable treasuryFee;

    IOracle public oracle;
    uint256 public previousPrice;

    // Initialization state
    bool public initialized = false;

    // Events
    event Rebalanced(
        address indexed caller,
        uint256 indexed blockNumber,
        uint256 oldPrice,
        uint256 newPrice,
        uint256 priceChangePercent,
        uint256 bullReservesBefore,
        uint256 bearReservesBefore,
        uint256 bullReservesAfter,
        uint256 bearReservesAfter,
        uint256 transferAmount,
        bool wasTransferToBull,
        uint256 timestamp
    );

    event PoolInitialized(
        address indexed creator, uint256 totalDeposit, uint256 bullDeposit, uint256 bearDeposit, uint256 timestamp
    );

    error InvalidAddress();
    error InvalidFeeConfiguration();
    error PoolAlreadyInitialized();

    constructor(
        string memory _poolName,
        address _baseToken,
        address _vaultCreator,
        address _oracle,
        string memory bullName,
        string memory bullSymbol,
        string memory bearName,
        string memory bearSymbol,
        uint256 _mintFee,
        uint256 _burnFee,
        uint256 _creatorFee,
        uint256 _treasuryFee,
        uint256 // _initialDeposit - Handled by factory, kept for interface compatibility
    ) Ownable(_vaultCreator) {
        if (_baseToken == address(0) || _vaultCreator == address(0) || _oracle == address(0)) revert InvalidAddress();
        if (bytes(_poolName).length == 0) revert("Invalid name");

        if (
            _mintFee + _creatorFee + _treasuryFee >= DENOMINATOR || _burnFee + _creatorFee + _treasuryFee >= DENOMINATOR
        ) {
            revert InvalidFeeConfiguration();
        }

        poolName = _poolName;
        oracle = IOracle(_oracle);
        baseToken = IERC20(_baseToken);
        vaultCreator = _vaultCreator;

        mintFee = _mintFee;
        burnFee = _burnFee;
        creatorFee = _creatorFee;
        treasuryFee = _treasuryFee;

        previousPrice = oracle.getLatestPrice();

        bullCoin = new Coin(
            bullName,
            bullSymbol,
            _baseToken,
            _vaultCreator,
            address(this),
            _mintFee,
            _burnFee,
            _creatorFee,
            _treasuryFee
        );

        bearCoin = new Coin(
            bearName,
            bearSymbol,
            _baseToken,
            _vaultCreator,
            address(this),
            _mintFee,
            _burnFee,
            _creatorFee,
            _treasuryFee
        );

        bullCoin.setOtherCoin(address(bearCoin));
        bearCoin.setOtherCoin(address(bullCoin));

        // Note: Initial deposit is now handled by factory after pool creation
    }

    function initialize(uint256 initialDeposit) external {
        require(!initialized, "Already initialized");
        require(initialDeposit > 0, "Invalid deposit");

        uint256 halfDeposit = initialDeposit / 2;

        // Transfer tokens from caller to coins
        baseToken.safeTransferFrom(msg.sender, address(bullCoin), halfDeposit);
        baseToken.safeTransferFrom(msg.sender, address(bearCoin), halfDeposit);

        // Mint initial supply to vault creator
        bullCoin.mintInitialSupply(halfDeposit);
        bearCoin.mintInitialSupply(halfDeposit);

        initialized = true;
        emit PoolInitialized(msg.sender, initialDeposit, halfDeposit, halfDeposit, block.timestamp);
    }

    function rebalance() external nonReentrant {
        uint256 newPrice = oracle.getLatestPrice();
        uint256 oldPrice = previousPrice;

        if (newPrice == 0 || oldPrice == 0) return;

        uint256 bullReservesBefore = baseToken.balanceOf(address(bullCoin));
        uint256 bearReservesBefore = baseToken.balanceOf(address(bearCoin));
        uint256 totalReserves = bullReservesBefore + bearReservesBefore;

        if (totalReserves == 0) {
            previousPrice = newPrice;
            emit Rebalanced(
                msg.sender,
                block.number,
                oldPrice,
                newPrice,
                _calculatePriceChangePercent(oldPrice, newPrice),
                0,
                0,
                0,
                0,
                0,
                false,
                block.timestamp
            );
            return;
        }

        if (newPrice == oldPrice) {
            emit Rebalanced(
                msg.sender,
                block.number,
                oldPrice,
                newPrice,
                0, // 0% change
                bullReservesBefore,
                bearReservesBefore,
                bullReservesBefore,
                bearReservesBefore,
                0, // No transfer
                false,
                block.timestamp
            );
            return;
        }

        uint256 adjustedBull = (bullReservesBefore * newPrice) / oldPrice;
        uint256 adjustedBear = (bearReservesBefore * oldPrice) / newPrice;
        uint256 denominator = adjustedBull + adjustedBear;
        require(denominator > 0, "Invalid denominator");

        uint256 targetBull = (totalReserves * adjustedBull) / denominator;
        uint256 transferAmount;
        bool wasTransferToBull;

        if (targetBull > bullReservesBefore) {
            transferAmount = targetBull - bullReservesBefore;
            bearCoin.transferReserveToOther(transferAmount);
            wasTransferToBull = true;
        } else {
            transferAmount = bullReservesBefore - targetBull;
            bullCoin.transferReserveToOther(transferAmount);
            wasTransferToBull = false;
        }

        previousPrice = newPrice;

        emit Rebalanced(
            msg.sender,
            block.number,
            oldPrice,
            newPrice,
            _calculatePriceChangePercent(oldPrice, newPrice),
            bullReservesBefore,
            bearReservesBefore,
            baseToken.balanceOf(address(bullCoin)),
            baseToken.balanceOf(address(bearCoin)),
            transferAmount,
            wasTransferToBull,
            block.timestamp
        );
    }

    function _calculatePriceChangePercent(uint256 oldPrice, uint256 newPrice) internal pure returns (uint256) {
        if (oldPrice == 0) return 0;

        if (newPrice > oldPrice) {
            return ((newPrice - oldPrice) * 10000) / oldPrice; // Basis points (0.01%)
        } else {
            return ((oldPrice - newPrice) * 10000) / oldPrice; // Basis points (0.01%)
        }
    }

    function updateOracle(address newOracle) external onlyOwner {
        if (newOracle == address(0)) revert InvalidAddress();

        oracle = IOracle(newOracle);
        previousPrice = oracle.getLatestPrice();
    }

    function getCurrentPrice() external view returns (uint256) {
        return oracle.getLatestPrice();
    }

    function getPoolStats()
        external
        view
        returns (
            uint256 bullReserves,
            uint256 bearReserves,
            uint256 totalReserves,
            uint256 currentPrice,
            uint256 lastPrice
        )
    {
        bullReserves = baseToken.balanceOf(address(bullCoin));
        bearReserves = baseToken.balanceOf(address(bearCoin));
        totalReserves = bullReserves + bearReserves;
        currentPrice = oracle.getLatestPrice();
        lastPrice = previousPrice;
    }
}
