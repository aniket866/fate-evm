// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";

interface IPredictionPool {
    function rebalance() external;
}

/// @title Vault-backed ERC20 for prediction outcomes
/// @notice Minted/burned against an underlying `asset` with fees and automatic pool rebalancing
contract Coin is ERC20 {
    using SafeERC20 for IERC20;

    // Errors
    error OnlyPredictionPool();
    error ZeroAddress();
    error SupplyWouldBecomeZero();
    error InvalidFeeConfiguration();

    // Constants
    uint256 public constant DENOMINATOR = 100000;
    address public immutable treasury = 0xc1D2A8bdC1476Dc49fbc7a6678B16d6bA0d06c38;

    // Immutable config
    IERC20 public immutable asset;
    address public immutable vaultCreator;
    address public immutable predictionPool;

    // Pairing
    address public otherCoin; // The other coin in the pair (Bear/Bull)

    // Fees
    uint256 public immutable mintFee;
    uint256 public immutable burnFee;
    uint256 public immutable creatorFee;
    uint256 public immutable treasuryFee;

    // Events for P&L Tracking and Analytics
    event Buy(address indexed buyer, address indexed to, uint256 amountAsset, uint256 amountCoin, uint256 feePaid);

    event Sell(address indexed seller, uint256 amountAsset, uint256 amountCoin, uint256 feePaid);

    event CoinTransfer(address indexed from, address indexed to, uint256 amountSent, uint256 amountReceived);

    // Detailed P&L Tracking Events
    event DetailedBuy(
        address indexed buyer,
        address indexed to,
        uint256 indexed blockNumber,
        uint256 amountAsset,
        uint256 amountCoin,
        uint256 pricePerCoin,
        uint256 totalSupplyBefore,
        uint256 totalSupplyAfter,
        uint256 reserveBalance,
        uint256 timestamp
    );

    event DetailedSell(
        address indexed seller,
        uint256 indexed blockNumber,
        uint256 amountAsset,
        uint256 amountCoin,
        uint256 pricePerCoin,
        uint256 totalSupplyBefore,
        uint256 totalSupplyAfter,
        uint256 reserveBalance,
        uint256 timestamp
    );

    // Fee Distribution Events
    event FeeDistribution( // "BUY" or "SELL"
        address indexed user,
        string indexed transactionType,
        uint256 indexed blockNumber,
        uint256 totalFeeAmount,
        uint256 vaultFeeAmount,
        uint256 treasuryFeeAmount,
        uint256 creatorFeeAmount,
        address treasury,
        address creator,
        uint256 timestamp
    );

    // Modifiers
    modifier onlyPredictionPool() {
        if (msg.sender != predictionPool) revert OnlyPredictionPool();
        _;
    }

    constructor(
        string memory name,
        string memory symbol,
        address _asset,
        address _vaultCreator,
        address _predictionPool,
        uint256 _mintFee,
        uint256 _burnFee,
        uint256 _creatorFee,
        uint256 _treasuryFee
    ) ERC20(name, symbol) {
        if (_asset == address(0) || _vaultCreator == address(0) || _predictionPool == address(0)) {
            revert ZeroAddress();
        }

        if (
            _mintFee + _creatorFee + _treasuryFee >= DENOMINATOR || _burnFee + _creatorFee + _treasuryFee >= DENOMINATOR
        ) {
            revert InvalidFeeConfiguration();
        }

        asset = IERC20(_asset);
        vaultCreator = _vaultCreator;
        predictionPool = _predictionPool;

        mintFee = _mintFee;
        burnFee = _burnFee;
        creatorFee = _creatorFee;
        treasuryFee = _treasuryFee;
    }

    function setOtherCoin(address _otherCoin) external onlyPredictionPool {
        if (otherCoin != address(0)) revert("Other coin already set");
        if (_otherCoin == address(0)) revert ZeroAddress();
        otherCoin = _otherCoin;
    }

    function mintInitialSupply(uint256 amount) external onlyPredictionPool {
        require(totalSupply() == 0, "Initial supply already minted");
        _mint(vaultCreator, amount); // Mint to creator
    }

    function priceBuy() public view returns (uint256) {
        return totalSupply() == 0 ? DENOMINATOR : divUp(asset.balanceOf(address(this)) * DENOMINATOR, totalSupply());
    }

    function priceSell() public view returns (uint256) {
        return totalSupply() == 0 ? DENOMINATOR : asset.balanceOf(address(this)) * DENOMINATOR / totalSupply();
    }

    function buy(address receiver, uint256 amountAsset) external returns (uint256 amountCoin) {
        IPredictionPool(predictionPool).rebalance();

        uint256 totalFees;
        (amountCoin, totalFees) = _chargeFeesAndMint(msg.sender, amountAsset, receiver);

        emit Buy(msg.sender, receiver, amountAsset, amountCoin, totalFees);

        emit DetailedBuy(
            msg.sender,
            receiver,
            block.number,
            amountAsset,
            amountCoin,
            priceBuy(),
            totalSupply() - amountCoin,
            totalSupply(),
            asset.balanceOf(address(this)),
            block.timestamp
        );

        (uint256 vaultAmount, uint256 treasuryAmount, uint256 vaultCreatorAmount) =
            calculateFees(amountAsset, mintFee, treasuryFee, creatorFee);
        emit FeeDistribution(
            msg.sender,
            "BUY",
            block.number,
            totalFees,
            vaultAmount,
            treasuryAmount,
            vaultCreatorAmount,
            treasury,
            vaultCreator,
            block.timestamp
        );
    }

    function sell(uint256 amountCoin) external returns (uint256 amountAsset) {
        IPredictionPool(predictionPool).rebalance();

        uint256 currentSupply = totalSupply();
        if (currentSupply <= amountCoin) revert SupplyWouldBecomeZero();

        uint256 feePaid;
        (amountAsset, feePaid) = _burnAndChargeFees(msg.sender, amountCoin);
        asset.safeTransfer(msg.sender, amountAsset);

        emit Sell(msg.sender, amountAsset, amountCoin, feePaid);

        emit DetailedSell(
            msg.sender,
            block.number,
            amountAsset,
            amountCoin,
            priceSell(),
            currentSupply,
            totalSupply(),
            asset.balanceOf(address(this)),
            block.timestamp
        );
    }

    function _chargeFeesAndMint(address from, uint256 amountAsset, address to)
        internal
        returns (uint256 amountCoin, uint256 totalFees)
    {
        (uint256 vaultAmount, uint256 treasuryAmount, uint256 vaultCreatorAmount) =
            calculateFees(amountAsset, mintFee, treasuryFee, creatorFee);
        totalFees = vaultAmount + treasuryAmount + vaultCreatorAmount;
        uint256 amountAfterFees = amountAsset - totalFees;

        uint256 price = priceBuy();

        asset.safeTransferFrom(from, address(this), amountAfterFees + vaultAmount);
        asset.safeTransferFrom(from, treasury, treasuryAmount);
        asset.safeTransferFrom(from, vaultCreator, vaultCreatorAmount);

        amountCoin = divUp(DENOMINATOR * amountAfterFees, price);
        _mint(to, amountCoin);
    }

    function _burnAndChargeFees(address from, uint256 amountCoin)
        internal
        returns (uint256 amountAsset, uint256 totalFees)
    {
        uint256 amountAssetBeforeFees = (amountCoin * priceSell()) / DENOMINATOR;
        _burn(from, amountCoin);
        (uint256 vaultAmount, uint256 treasuryAmount, uint256 vaultCreatorAmount) =
            calculateFees(amountAssetBeforeFees, burnFee, treasuryFee, creatorFee);
        totalFees = vaultAmount + treasuryAmount + vaultCreatorAmount;
        amountAsset = amountAssetBeforeFees - totalFees;

        asset.safeTransfer(otherCoin, vaultAmount);
        asset.safeTransfer(treasury, treasuryAmount);
        asset.safeTransfer(vaultCreator, vaultCreatorAmount);

        emit FeeDistribution(
            from,
            "SELL",
            block.number,
            totalFees,
            vaultAmount,
            treasuryAmount,
            vaultCreatorAmount,
            treasury,
            vaultCreator,
            block.timestamp
        );
    }

    function calculateFees(uint256 amount, uint256 vaultFee, uint256 _treasuryFee, uint256 _vaultCreatorFee)
        public
        pure
        returns (uint256 vaultAmount, uint256 treasuryAmount, uint256 vaultCreatorAmount)
    {
        vaultAmount = divUp(amount * vaultFee, DENOMINATOR);
        treasuryAmount = divUp(amount * _treasuryFee, DENOMINATOR);
        vaultCreatorAmount = divUp(amount * _vaultCreatorFee, DENOMINATOR);
    }

    function transfer(address to, uint256 value) public override returns (bool) {
        _transferCoin(_msgSender(), to, value);
        return true;
    }

    function transferFrom(address from, address to, uint256 value) public override returns (bool) {
        _spendAllowance(from, _msgSender(), value);
        _transferCoin(from, to, value);
        return true;
    }

    function _transferCoin(address from, address to, uint256 amountCoin) internal {
        if (from == address(0)) revert ERC20InvalidSender(address(0));
        if (to == address(0)) revert ERC20InvalidReceiver(address(0));

        uint256 currentSupply = totalSupply();

        // Prevent supply from going to zero during transfer
        if (currentSupply <= amountCoin) revert SupplyWouldBecomeZero();

        uint256 amountAfterBurnFees;
        uint256 feePaid;
        (amountAfterBurnFees, feePaid) = _burnAndChargeFees(from, amountCoin);

        (uint256 amountCoinToMint,) = _chargeFeesAndMint(address(this), amountAfterBurnFees, to);
        emit CoinTransfer(from, to, amountCoin, amountCoinToMint);
    }

    function transferReserveToOther(uint256 amount) external onlyPredictionPool {
        if (otherCoin == address(0)) revert("Invalid other coin address");
        asset.safeTransfer(otherCoin, amount);
    }

    // Utility functions
    function divUp(uint256 a, uint256 b) internal pure returns (uint256) {
        return (a + b - 1) / b;
    }

    function min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }

    function max(uint256 a, uint256 b) internal pure returns (uint256) {
        return a > b ? a : b;
    }
}
