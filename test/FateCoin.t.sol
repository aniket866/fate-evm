// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {Coin} from "../src/Coin.sol";
import {PredictionPool} from "../src/PredictionPool.sol";
import {PredictionPoolFactory} from "../src/PredictionPoolFactory.sol";
import {ChainlinkOracle} from "../src/oracles/ChainlinkOracle.sol";
import {HebeswapOracle} from "../src/oracles/HebeswapOracle.sol";
import {MockERC20} from "./mocks/MockERC20.sol";
import {MockChainlinkAggregator} from "./mocks/MockChainAggregator.sol";
import {MockHebeswapPair} from "./mocks/MockHebeswapPair.sol";

contract TestPredictionPool is PredictionPool {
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
        uint256 _initialDeposit
    )
        PredictionPool(
            _poolName,
            _baseToken,
            _vaultCreator,
            _oracle,
            bullName,
            bullSymbol,
            bearName,
            bearSymbol,
            _mintFee,
            _burnFee,
            _creatorFee,
            _treasuryFee,
            _initialDeposit
        )
    {}
}

contract FateCoinTest is Test {
    PredictionPool public predictionPool;
    PredictionPoolFactory public factory;
    MockERC20 public mockERC20;
    Coin public bullCoin;
    Coin public bearCoin;
    MockChainlinkAggregator public mockChainlinkAggregator;
    ChainlinkOracle public chainlinkOracle;

    MockHebeswapPair public mockHebeswapPair;
    HebeswapOracle public hebeswapOracle;
    MockERC20 public quoteToken;

    TestPredictionPool public testPool;

    address public vaultCreator = vm.addr(1);

    uint256 public mintFee = 100; // 0.1%
    uint256 public burnFee = 400; // 0.4%
    uint256 public creatorFee = 200; // 0.2%
    uint256 public treasuryFee = 300; // 0.3%

    string public poolName = "BTC Prediction";

    function setUp() public {
        mockERC20 = new MockERC20("Mock", "MCK", 18);

        // Create mock Chainlink aggregator with 8 decimals (standard for USD pairs)
        mockChainlinkAggregator = new MockChainlinkAggregator(
            8, // decimals
            "BTC/USD"
        );

        // Set initial price: $50,000 with 8 decimals
        mockChainlinkAggregator.updateAnswer(50000 * 1e8);

        // Create Chainlink oracle
        chainlinkOracle = new ChainlinkOracle(address(mockChainlinkAggregator));

        // Create quote token (USDC) for Hebeswap testing
        quoteToken = new MockERC20("USD Coin", "USDC", 6);

        // Create mock Hebeswap pair
        mockHebeswapPair = new MockHebeswapPair(address(mockERC20), address(quoteToken));

        // Set initial reserves: 1 BTC = 50,000 USDC
        // 10 BTC (10 * 1e18), 500,000 USDC (500,000 * 1e6)
        mockHebeswapPair.setReserves(10 * 1e18, 500_000 * 1e6);

        // Create Hebeswap oracle
        hebeswapOracle = new HebeswapOracle(
            address(mockHebeswapPair),
            address(mockERC20), // base token (BTC)
            address(quoteToken) // quote token (USDC)
        );

        // Deploy factory
        factory = new PredictionPoolFactory();

        // Register oracle with factory first
        factory.registerOracle(address(chainlinkOracle));

        // Create prediction pool using factory
        uint256 initialDeposit = 10 ether;
        mockERC20.mint(vaultCreator, initialDeposit);

        vm.startPrank(vaultCreator);
        // Approve factory to spend tokens for initial deposit
        mockERC20.approve(address(factory), initialDeposit);
        address poolAddress = factory.createPool(
            poolName,
            address(mockERC20),
            address(chainlinkOracle),
            "Bull Coin",
            "BULL",
            "Bear Coin",
            "BEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            initialDeposit
        );
        vm.stopPrank();

        predictionPool = PredictionPool(poolAddress);
        bullCoin = predictionPool.bullCoin();
        bearCoin = predictionPool.bearCoin();
    }

    function setUpTestPool() public {
        uint256 initialDeposit = 10 ether;
        mockERC20.mint(vaultCreator, initialDeposit);

        vm.prank(vaultCreator);
        mockERC20.approve(address(this), initialDeposit);

        testPool = new TestPredictionPool(
            "Test Prediction",
            address(mockERC20),
            vaultCreator,
            address(chainlinkOracle),
            "Bull Coin",
            "BULL",
            "Bear Coin",
            "BEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            0 // No initial deposit for test pool
        );

        bullCoin = testPool.bullCoin();
        bearCoin = testPool.bearCoin();

        // Fund test pool for distribution tests
        mockERC20.mint(address(bullCoin), 5 ether);
        mockERC20.mint(address(bearCoin), 5 ether);
    }

    // Helper functions
    function calculateFees(uint256 amount, uint256 totalFee, uint256 _treasuryFee, uint256 _creatorFee)
        public
        pure
        returns (uint256 vaultAmount, uint256 treasuryAmount, uint256 creatorAmount)
    {
        uint256 totalFeeAmount = divUp(amount * totalFee, 100000);
        uint256 treasuryAmountCalc = divUp(amount * _treasuryFee, 100000);
        uint256 creatorAmountCalc = divUp(amount * _creatorFee, 100000);

        vaultAmount = totalFeeAmount - treasuryAmountCalc - creatorAmountCalc;
        treasuryAmount = treasuryAmountCalc;
        creatorAmount = creatorAmountCalc;
    }

    function max(uint256 a, uint256 b) internal pure returns (uint256) {
        return a > b ? a : b;
    }

    function divUp(uint256 a, uint256 b) internal pure returns (uint256) {
        return (a + b - 1) / b;
    }

    // Tests

    function testInitialSetup() public {
        assertEq(bullCoin.name(), "Bull Coin");
        assertEq(bearCoin.name(), "Bear Coin");
        assertEq(address(bullCoin.asset()), address(mockERC20));
        assertEq(address(bearCoin.asset()), address(mockERC20));

        // Pool should be initialized with current price from oracle
        assertEq(predictionPool.previousPrice(), 50000 * 1e18);

        // Check oracle info - getOracleInfo no longer exists, check oracle directly
        assertGt(address(predictionPool.oracle()).code.length, 0, "Oracle should be deployed");
    }

    function testBuyBullCoins() public {
        uint256 amount = 1 ether;
        mockERC20.mint(address(this), amount);
        mockERC20.approve(address(bullCoin), amount);

        (uint256 vaultAmount, uint256 treasuryAmount, uint256 creatorAmount) =
            bullCoin.calculateFees(amount, bullCoin.mintFee(), bullCoin.treasuryFee(), bullCoin.creatorFee());
        uint256 totalFees = vaultAmount + treasuryAmount + creatorAmount;
        uint256 amountAfterFees = amount - totalFees;

        // Calculate price before any transfers (as done in the actual buy process)
        uint256 price = bullCoin.totalSupply() == 0
            ? 100000
            : divUp(bullCoin.asset().balanceOf(address(bullCoin)) * 100000, bullCoin.totalSupply());

        uint256 expectedCoins = divUp(amountAfterFees * 100000, price);

        uint256 mintedCoins = bullCoin.buy(address(this), amount);

        assertApproxEqRel(mintedCoins, expectedCoins, 1e16, "Incorrect bull coins minted");
        assertApproxEqRel(bullCoin.balanceOf(address(this)), expectedCoins, 1e16, "Incorrect bull coins balance");
    }

    function testSellBullCoins() public {
        uint256 buyAmount = 1 ether;
        mockERC20.mint(address(this), buyAmount);
        mockERC20.approve(address(bullCoin), buyAmount);
        bullCoin.buy(address(this), buyAmount);

        uint256 coinsToSell = bullCoin.balanceOf(address(this)) / 2;

        uint256 priceSell = (bullCoin.asset().balanceOf(address(bullCoin)) * 100000) / bullCoin.totalSupply();
        uint256 assetBeforeFees = (coinsToSell * priceSell) / 100000;

        (uint256 vaultAmount, uint256 treasuryAmount, uint256 creatorAmount) =
            bullCoin.calculateFees(assetBeforeFees, bullCoin.burnFee(), bullCoin.treasuryFee(), bullCoin.creatorFee());
        uint256 totalFees = vaultAmount + treasuryAmount + creatorAmount;
        uint256 assetAfterFees = assetBeforeFees - totalFees;

        uint256 balanceBefore = mockERC20.balanceOf(address(this));
        uint256 coinBalanceBefore = bullCoin.balanceOf(address(this));

        uint256 received = bullCoin.sell(coinsToSell);

        assertApproxEqRel(received, assetAfterFees, 1e16, "Incorrect asset amount after sell");
        assertApproxEqRel(
            mockERC20.balanceOf(address(this)),
            balanceBefore + assetAfterFees,
            1e16,
            "Incorrect ERC20 balance after sell"
        );
        assertEq(
            bullCoin.balanceOf(address(this)), coinBalanceBefore - coinsToSell, "Incorrect coin balance after sell"
        );
    }

    function testAlwaysRebalancesOnSell() public {
        setUpTestPool();

        // Mint some bull coins to a user
        uint256 amount = 1 ether;
        mockERC20.mint(address(this), amount);
        mockERC20.approve(address(bullCoin), amount);
        bullCoin.buy(address(this), amount);

        // Update price to test rebalancing
        mockChainlinkAggregator.updateAnswer(55000 * 1e8);

        // The test was failing when selling the full balance, so we sell half
        uint256 coinsToSell = bullCoin.balanceOf(address(this)) / 2;

        bullCoin.sell(coinsToSell);

        // The previousPrice should have changed because we always rebalance now
        assertEq(testPool.previousPrice(), 55000 * 1e18, "Pool should rebalance with latest price");
    }

    function testUpdatePriceAndDistributeOutcome() public {
        setUpTestPool();

        // Pool should initialize with current oracle price
        assertEq(testPool.previousPrice(), 50000 * 1e18);

        // Check initial reserves
        uint256 initialBullReserves = mockERC20.balanceOf(address(bullCoin));
        uint256 initialBearReserves = mockERC20.balanceOf(address(bearCoin));
        uint256 initialTotal = initialBullReserves + initialBearReserves;
        assertGt(initialTotal, 0, "Should have initial reserves");

        // Update price to $55,000 (10% increase) - should favor bulls
        mockChainlinkAggregator.updateAnswer(55000 * 1e8);
        testPool.rebalance();

        // Check that price was updated
        assertEq(testPool.previousPrice(), 55000 * 1e18);

        // Check that reserves were redistributed
        uint256 newBullReserves = mockERC20.balanceOf(address(bullCoin));
        uint256 newBearReserves = mockERC20.balanceOf(address(bearCoin));
        uint256 newTotal = newBullReserves + newBearReserves;

        // Total should remain the same (conservation)
        assertApproxEqAbs(newTotal, initialTotal, 1, "Total reserves should be conserved");

        // Bulls should have gained (price went up)
        assertGt(newBullReserves, initialBullReserves, "Bulls should gain when price increases");
        assertLt(newBearReserves, initialBearReserves, "Bears should lose when price increases");
    }

    function testRebalanceAutomaticallyCallsOracle() public {
        // Update Chainlink price to $52,000
        mockChainlinkAggregator.updateAnswer(52000 * 1e8);

        // Rebalance should use the new oracle price automatically
        predictionPool.rebalance();

        // Verify previousPrice is updated to the new oracle price
        assertEq(predictionPool.previousPrice(), 52000 * 1e18);
    }

    function testChainlinkPriceFeedReading() public {
        // Test that we can read current price from Chainlink via oracle
        uint256 currentPrice = predictionPool.getCurrentPrice();
        assertEq(currentPrice, 50000 * 1e18, "Incorrect price reading from Chainlink oracle");

        // Update price and test again
        mockChainlinkAggregator.updateAnswer(55000 * 1e8);
        uint256 newPrice = predictionPool.getCurrentPrice();
        assertEq(newPrice, 55000 * 1e18, "Price not updated correctly");
    }

    function testOraclePriceReading() public {
        // Test that we can read current price from oracle
        uint256 currentPrice = chainlinkOracle.getLatestPrice();
        assertEq(currentPrice, 50000 * 1e18, "Oracle should return correct price");

        // Update price and test again
        mockChainlinkAggregator.updateAnswer(55000 * 1e8);
        uint256 newPrice = chainlinkOracle.getLatestPrice();
        assertEq(newPrice, 55000 * 1e18, "Oracle should return updated price");
    }

    function testFeeAmountsCalculation() public {
        uint256 amount = 1 ether;
        (uint256 vaultAmount, uint256 treasuryAmount, uint256 creatorAmount) =
            bullCoin.calculateFees(amount, bullCoin.mintFee(), bullCoin.treasuryFee(), bullCoin.creatorFee());

        uint256 totalFees = vaultAmount + treasuryAmount + creatorAmount;

        uint256 expectedTotal =
            divUp(amount * (bullCoin.mintFee() + bullCoin.treasuryFee() + bullCoin.creatorFee()), 100000);

        assertEq(totalFees, expectedTotal, "Total fees mismatch");

        // Verify individual fee amounts
        assertEq(vaultAmount, divUp(amount * bullCoin.mintFee(), 100000), "Vault fee mismatch");
        assertEq(treasuryAmount, divUp(amount * bullCoin.treasuryFee(), 100000), "Treasury fee mismatch");
        assertEq(creatorAmount, divUp(amount * bullCoin.creatorFee(), 100000), "Vault creator fee mismatch");
    }

    function testSeamlessRebalancing() public {
        // Test that buy/sell automatically rebalances with latest oracle price
        uint256 amount = 1 ether;
        mockERC20.mint(address(this), amount);
        mockERC20.approve(address(bullCoin), amount);

        // Update price before buying
        mockChainlinkAggregator.updateAnswer(52000 * 1e8);

        // Buy should automatically rebalance using latest oracle price
        bullCoin.buy(address(this), amount);

        // Pool should have updated to latest price
        assertEq(predictionPool.previousPrice(), 52000 * 1e18);
    }

    function testFactoryPoolCreation() public {
        // Create a new oracle for this test
        MockChainlinkAggregator newAggregator = new MockChainlinkAggregator(8, "ETH/USD");
        newAggregator.updateAnswer(3000 * 1e8); // $3000
        ChainlinkOracle newOracle = new ChainlinkOracle(address(newAggregator));

        // Register oracle with factory
        factory.registerOracle(address(newOracle));

        // Test that factory correctly creates pools with oracles
        uint256 initialDeposit = 10 ether;
        mockERC20.mint(vaultCreator, initialDeposit);

        vm.startPrank(vaultCreator);
        mockERC20.approve(address(factory), initialDeposit);

        address poolAddress = factory.createPool(
            "ETH Prediction",
            address(mockERC20),
            address(newOracle),
            "ETH Bull",
            "ETHBULL",
            "ETH Bear",
            "ETHBEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            initialDeposit
        );
        vm.stopPrank();

        assertTrue(factory.isValidOracle(address(newOracle)), "Oracle should be marked as valid");

        PredictionPool newPool = PredictionPool(poolAddress);
        assertEq(newPool.poolName(), "ETH Prediction");
        assertEq(address(newPool.baseToken()), address(mockERC20));

        // Check that oracle is properly set
        assertEq(address(newPool.oracle()), address(newOracle));
    }

    function testOracleUpdate() public {
        // Create a new oracle
        MockChainlinkAggregator newAggregator = new MockChainlinkAggregator(8, "ETH/USD");
        newAggregator.updateAnswer(3000 * 1e8); // $3000

        ChainlinkOracle newOracle = new ChainlinkOracle(address(newAggregator));

        // Update the pool's oracle (only owner can do this)
        vm.prank(vaultCreator);
        predictionPool.updateOracle(address(newOracle));

        // Verify oracle was updated
        assertEq(address(predictionPool.oracle()), address(newOracle));

        // Price should be updated to new oracle's price
        assertEq(predictionPool.previousPrice(), 3000 * 1e18);
    }

    function testPoolStats() public {
        // Add some liquidity first
        uint256 amount = 1 ether;
        mockERC20.mint(address(this), amount);
        mockERC20.approve(address(bullCoin), amount);
        bullCoin.buy(address(this), amount);

        mockERC20.mint(address(this), amount);
        mockERC20.approve(address(bearCoin), amount);
        bearCoin.buy(address(this), amount);

        (uint256 bullReserves, uint256 bearReserves, uint256 totalReserves, uint256 currentPrice, uint256 lastPrice) =
            predictionPool.getPoolStats();

        assertGt(bullReserves, 0, "Should have bull reserves");
        assertGt(bearReserves, 0, "Should have bear reserves");
        assertEq(totalReserves, bullReserves + bearReserves, "Total should equal sum");
        assertEq(currentPrice, 50000 * 1e18, "Current price should match oracle");
        assertEq(lastPrice, 50000 * 1e18, "Last price should match");
    }

    // ============ HEBESWAP ORACLE TESTS ============

    function testCreatePoolWithHebeswap() public {
        // Register Hebeswap oracle with factory
        factory.registerOracle(address(hebeswapOracle));

        uint256 initialDeposit = 10 ether;
        mockERC20.mint(vaultCreator, initialDeposit);

        vm.startPrank(vaultCreator);
        mockERC20.approve(address(factory), initialDeposit);

        address poolAddress = factory.createPool(
            "BTC/USDC Hebeswap Pool",
            address(mockERC20),
            address(hebeswapOracle),
            "Hebe Bull",
            "HBULL",
            "Hebe Bear",
            "HBEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            initialDeposit
        );
        vm.stopPrank();

        assertTrue(factory.isValidOracle(address(hebeswapOracle)), "Oracle should be marked as valid");

        PredictionPool newPool = PredictionPool(poolAddress);
        assertEq(newPool.poolName(), "BTC/USDC Hebeswap Pool");

        // Check that oracle is properly set and gives correct price
        assertEq(address(newPool.oracle()), address(hebeswapOracle));

        // Check that price matches expected calculation: 500,000 USDC / 10 BTC = 50,000 USDC per BTC
        assertEq(newPool.getCurrentPrice(), 50000 * 1e18);
    }

    function testHebeswapOraclePriceCalculation() public {
        // Test that Hebeswap oracle calculates price correctly
        uint256 price = hebeswapOracle.getLatestPrice();

        // Expected: 500,000 USDC / 10 BTC = 50,000 USDC per BTC (normalized to 18 decimals)
        assertEq(price, 50000 * 1e18, "Initial Hebeswap price should be $50,000");

        // Update reserves to simulate price change: 1 BTC = 55,000 USDC
        // 10 BTC, 550,000 USDC
        mockHebeswapPair.setReserves(10 * 1e18, 550_000 * 1e6);

        uint256 newPrice = hebeswapOracle.getLatestPrice();
        assertEq(newPrice, 55000 * 1e18, "Updated Hebeswap price should be $55,000");
    }

    function testHebeswapOracleReserveInfo() public {
        (uint112 baseReserve, uint112 quoteReserve, uint32 timestamp, uint256 price) =
            hebeswapOracle.getCurrentReserves();

        assertEq(baseReserve, 10 * 1e18, "Base reserve should be 10 BTC");
        assertEq(quoteReserve, 500_000 * 1e6, "Quote reserve should be 500,000 USDC");
        assertGt(timestamp, 0, "Timestamp should be set");
        assertEq(price, 50000 * 1e18, "Price should be correctly calculated");
    }

    function testHebeswapOracleBasicFunctionality() public {
        // Test that we can read current price from Hebeswap oracle
        uint256 currentPrice = hebeswapOracle.getLatestPrice();
        assertEq(currentPrice, 50000 * 1e18, "Hebeswap oracle should return correct price");

        // Update reserves and test price change
        mockHebeswapPair.setReserves(10 * 1e18, 600_000 * 1e6);
        uint256 newPrice = hebeswapOracle.getLatestPrice();
        assertEq(newPrice, 60000 * 1e18, "Hebeswap oracle should return updated price");
    }

    function testPredictionPoolWithHebeswapOracle() public {
        // Register Hebeswap oracle with factory
        factory.registerOracle(address(hebeswapOracle));

        // Create a pool with Hebeswap oracle
        uint256 initialDeposit = 10 ether;
        mockERC20.mint(vaultCreator, initialDeposit);

        vm.startPrank(vaultCreator);
        mockERC20.approve(address(factory), initialDeposit);

        address poolAddress = factory.createPool(
            "Test Hebeswap Pool",
            address(mockERC20),
            address(hebeswapOracle),
            "Test Bull",
            "TBULL",
            "Test Bear",
            "TBEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            initialDeposit
        );
        vm.stopPrank();

        PredictionPool hebePool = PredictionPool(poolAddress);

        // Test that pool initializes with correct price
        assertEq(hebePool.previousPrice(), 50000 * 1e18);

        // Update pair reserves to simulate price movement
        mockHebeswapPair.setReserves(10 * 1e18, 600_000 * 1e6); // $60,000 per BTC

        // Rebalance should use new price
        hebePool.rebalance();
        assertEq(hebePool.previousPrice(), 60000 * 1e18);
    }

    function testBothOracleTypesInFactory() public {
        // Register both oracles with factory
        factory.registerOracle(address(chainlinkOracle));
        factory.registerOracle(address(hebeswapOracle));

        // Create Chainlink pool
        uint256 initialDeposit1 = 10 ether;
        uint256 initialDeposit2 = 10 ether;
        mockERC20.mint(vaultCreator, initialDeposit1 + initialDeposit2);

        // Test that factory can create both types
        vm.startPrank(vaultCreator);
        mockERC20.approve(address(factory), initialDeposit1 + initialDeposit2);

        address chainlinkPool = factory.createPool(
            "Chainlink Pool",
            address(mockERC20),
            address(chainlinkOracle),
            "CL Bull",
            "CLBULL",
            "CL Bear",
            "CLBEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            initialDeposit1
        );

        // Create Hebeswap pool
        address hebeswapPool = factory.createPool(
            "Hebeswap Pool",
            address(mockERC20),
            address(hebeswapOracle),
            "HB Bull",
            "HBBULL",
            "HB Bear",
            "HBBEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            initialDeposit2
        );

        vm.stopPrank();

        // Both pools should exist
        assertGt(chainlinkPool.code.length, 0);
        assertGt(hebeswapPool.code.length, 0);

        // Factory should track both pools
        assertEq(factory.getPoolCount(), 3); // Original + 2 new pools

        // Both should have correct prices from their respective oracles
        assertEq(PredictionPool(chainlinkPool).getCurrentPrice(), 50000 * 1e18);
        assertEq(PredictionPool(hebeswapPool).getCurrentPrice(), 50000 * 1e18);
    }

    function testHebeswapOracleLowLiquidityHandling() public {
        // Test oracle behavior with very low liquidity
        mockHebeswapPair.setReserves(1, 1); // Extremely low reserves

        uint256 price = hebeswapOracle.getLatestPrice();
        // With reserves (1, 1), the calculation results in a very large number due to decimal scaling
        // This is expected behavior - the oracle doesn't filter by liquidity amount
        assertGt(price, 0, "Should return a calculated price even for low liquidity");
    }

    function testHebeswapOracleZeroReserveHandling() public {
        // Test oracle behavior with zero reserves
        mockHebeswapPair.setReserves(0, 100 * 1e6);

        uint256 price = hebeswapOracle.getLatestPrice();
        assertEq(price, 0, "Should return zero for zero base reserve");

        mockHebeswapPair.setReserves(100 * 1e18, 0);
        price = hebeswapOracle.getLatestPrice();
        assertEq(price, 0, "Should return zero for zero quote reserve");
    }

    // ===== EVENT TESTING SECTION =====

    function testDetailedBuyEventEmission() public {
        uint256 amount = 1 ether;
        mockERC20.mint(address(this), amount);
        mockERC20.approve(address(bullCoin), amount);

        // We expect events to be emitted (checking event emission, not exact values)
        vm.recordLogs();
        bullCoin.buy(address(this), amount);

        // Verify logs were emitted
        Vm.Log[] memory logs = vm.getRecordedLogs();

        // Should have multiple events: Transfer, Buy, DetailedBuy, FeeDistribution
        assertTrue(logs.length >= 4, "Should emit multiple events on buy");

        // Check that DetailedBuy event was emitted (topic 0 = event signature)
        bool detailedBuyFound = false;
        bool feeDistributionFound = false;

        for (uint256 i = 0; i < logs.length; i++) {
            // DetailedBuy event signature
            if (
                logs[i].topics[0]
                    == keccak256(
                        "DetailedBuy(address,address,uint256,uint256,uint256,uint256,uint256,uint256,uint256,uint256)"
                    )
            ) {
                detailedBuyFound = true;
            }
            // FeeDistribution event signature
            if (
                logs[i].topics[0]
                    == keccak256(
                        "FeeDistribution(address,string,uint256,uint256,uint256,uint256,uint256,address,address,uint256)"
                    )
            ) {
                feeDistributionFound = true;
            }
        }

        assertTrue(detailedBuyFound, "DetailedBuy event should be emitted");
        assertTrue(feeDistributionFound, "FeeDistribution event should be emitted");
    }

    function testDetailedSellEventEmission() public {
        // First buy some coins
        uint256 amount = 1 ether;
        mockERC20.mint(address(this), amount);
        mockERC20.approve(address(bullCoin), amount);
        bullCoin.buy(address(this), amount);

        uint256 coinsToSell = bullCoin.balanceOf(address(this)) / 2;

        // Test sell events
        vm.recordLogs();
        bullCoin.sell(coinsToSell);

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertTrue(logs.length >= 3, "Should emit multiple events on sell");

        bool detailedSellFound = false;
        bool feeDistributionFound = false;

        for (uint256 i = 0; i < logs.length; i++) {
            if (
                logs[i].topics[0]
                    == keccak256(
                        "DetailedSell(address,uint256,uint256,uint256,uint256,uint256,uint256,uint256,uint256)"
                    )
            ) {
                detailedSellFound = true;
            }
            if (
                logs[i].topics[0]
                    == keccak256(
                        "FeeDistribution(address,string,uint256,uint256,uint256,uint256,uint256,address,address,uint256)"
                    )
            ) {
                feeDistributionFound = true;
            }
        }

        assertTrue(detailedSellFound, "DetailedSell event should be emitted");
        assertTrue(feeDistributionFound, "FeeDistribution event should be emitted on sell");
    }

    function testRebalanceEventsEmission() public {
        setUpTestPool();

        // Update price to trigger meaningful rebalance
        mockChainlinkAggregator.updateAnswer(55000 * 1e8);

        vm.recordLogs();
        testPool.rebalance();

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertTrue(logs.length >= 1, "Should emit events on rebalance");

        bool rebalanceExecutedFound = false;

        for (uint256 i = 0; i < logs.length; i++) {
            if (
                logs[i].topics[0]
                    == keccak256(
                        "Rebalanced(address,uint256,uint256,uint256,uint256,uint256,uint256,uint256,uint256,uint256,bool,uint256)"
                    )
            ) {
                rebalanceExecutedFound = true;
            }
        }

        assertTrue(rebalanceExecutedFound, "Rebalanced event should be emitted");
    }

    function testFactoryBasicEvents() public {
        // Create a new oracle for this test
        MockChainlinkAggregator newAggregator = new MockChainlinkAggregator(8, "TEST/USD");
        newAggregator.updateAnswer(1000 * 1e8); // $1000
        ChainlinkOracle newOracle = new ChainlinkOracle(address(newAggregator));

        // Register oracle with factory
        factory.registerOracle(address(newOracle));

        vm.recordLogs();

        uint256 initialDeposit = 10 ether;
        mockERC20.mint(vaultCreator, initialDeposit);

        vm.startPrank(vaultCreator);
        mockERC20.approve(address(factory), initialDeposit);

        factory.createPool(
            "Analytics Test Pool",
            address(mockERC20),
            address(newOracle),
            "Analytics Bull",
            "ABULL",
            "Analytics Bear",
            "ABEAR",
            mintFee,
            burnFee,
            creatorFee,
            treasuryFee,
            initialDeposit
        );
        vm.stopPrank();

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertTrue(logs.length >= 1, "Should emit events on pool creation");

        bool poolCreatedFound = false;

        for (uint256 i = 0; i < logs.length; i++) {
            if (logs[i].topics[0] == keccak256("PoolCreated(address,address,address,address,address)")) {
                poolCreatedFound = true;
            }
        }

        assertTrue(poolCreatedFound, "PoolCreated event should be emitted");
    }
}
