// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "./PredictionPool.sol";
import "./oracles/ChainlinkOracle.sol";
import "./oracles/HebeswapOracle.sol";
import "./interfaces/IOracle.sol";
import "./interfaces/IAdapterFactory.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract PredictionPoolFactory {
    using SafeERC20 for IERC20;

    struct PoolParams {
        string name;
        address baseToken;
        address oracle;
        string bullName;
        string bullSymbol;
        string bearName;
        string bearSymbol;
        uint256 mintFee;
        uint256 burnFee;
        uint256 creatorFee;
        uint256 treasuryFee;
        uint256 initialDeposit;
    }

    event PoolCreated(
        address indexed pool, address indexed bullCoin, address indexed bearCoin, address creator, address oracle
    );

    address[] public allPools;
    mapping(address => address[]) public poolsByCreator;
    mapping(address => bool) public isValidOracle;

    error InvalidFeeConfiguration();
    error InvalidAddress();

    function createPool(
        string memory name,
        address baseToken,
        address oracle,
        string memory bullName,
        string memory bullSymbol,
        string memory bearName,
        string memory bearSymbol,
        uint256 mintFee,
        uint256 burnFee,
        uint256 creatorFee,
        uint256 treasuryFee,
        uint256 initialDeposit
    ) external returns (address pool) {
        if (!isValidOracle[oracle]) revert InvalidAddress();

        pool = _createPool(
            PoolParams({
                name: name,
                baseToken: baseToken,
                oracle: oracle,
                bullName: bullName,
                bullSymbol: bullSymbol,
                bearName: bearName,
                bearSymbol: bearSymbol,
                mintFee: mintFee,
                burnFee: burnFee,
                creatorFee: creatorFee,
                treasuryFee: treasuryFee,
                initialDeposit: initialDeposit
            })
        );
    }

    function _createPool(PoolParams memory params) internal returns (address pool) {
        if (
            params.mintFee + params.creatorFee + params.treasuryFee >= 100_000
                || params.burnFee + params.creatorFee + params.treasuryFee >= 100_000
        ) {
            revert InvalidFeeConfiguration();
        }

        if (params.oracle == address(0)) revert InvalidAddress();

        // Create pool with zero initial deposit first
        PredictionPool newPool = new PredictionPool(
            params.name,
            params.baseToken,
            msg.sender,
            params.oracle,
            params.bullName,
            params.bullSymbol,
            params.bearName,
            params.bearSymbol,
            params.mintFee,
            params.burnFee,
            params.creatorFee,
            params.treasuryFee,
            0 // Pass 0 for initial deposit
        );

        address poolAddr = address(newPool);

        // Handle initial deposit if provided
        if (params.initialDeposit > 0) {
            IERC20 baseToken = IERC20(params.baseToken);

            // Transfer tokens from creator to this factory first
            baseToken.safeTransferFrom(msg.sender, address(this), params.initialDeposit);

            // Approve pool to spend the tokens
            baseToken.approve(address(newPool), params.initialDeposit);

            // Pool's initialize function will handle the rest
            newPool.initialize(params.initialDeposit);
        }

        allPools.push(poolAddr);
        poolsByCreator[msg.sender].push(poolAddr);

        emit PoolCreated(poolAddr, address(newPool.bullCoin()), address(newPool.bearCoin()), msg.sender, params.oracle);

        return poolAddr;
    }

    /// @notice Creates a pool with any oracle adapter (generic, future-proof)
    /// @param adapterFactory Address of any IAdapterFactory implementation
    /// @param adapterParams ABI-encoded parameters for the specific adapter
    function createPoolWithAdapter(
        address adapterFactory,
        bytes memory adapterParams,
        string memory name,
        address baseToken,
        string memory bullName,
        string memory bullSymbol,
        string memory bearName,
        string memory bearSymbol,
        uint256 mintFee,
        uint256 burnFee,
        uint256 creatorFee,
        uint256 treasuryFee,
        uint256 initialDeposit
    ) external returns (address pool, address oracle) {
        oracle = IAdapterFactory(adapterFactory).createAdapter(adapterParams);

        pool = _createPool(
            PoolParams({
                name: name,
                baseToken: baseToken,
                oracle: oracle,
                bullName: bullName,
                bullSymbol: bullSymbol,
                bearName: bearName,
                bearSymbol: bearSymbol,
                mintFee: mintFee,
                burnFee: burnFee,
                creatorFee: creatorFee,
                treasuryFee: treasuryFee,
                initialDeposit: initialDeposit
            })
        );
    }

    function registerOracle(address oracle) external {
        isValidOracle[oracle] = true;
    }

    function getAllPools() external view returns (address[] memory) {
        return allPools;
    }

    function getPoolCount() external view returns (uint256) {
        return allPools.length;
    }
}
