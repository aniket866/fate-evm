// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "forge-std/Script.sol";
import "../src/PredictionPoolFactory.sol";
import "../src/ChainlinkAdapterFactory.sol";
import "../src/HebeswapAdapterFactory.sol";

/// @title Deploy Script
/// @notice Deployment script for factory contracts
/// @dev Deploys PredictionPoolFactory and ChainlinkAdapterFactory for all networks, HebeswapAdapterFactory only for ETC
contract DeployFactory is Script {
    function run() external {
        uint256 deployerKey = vm.envUint("PRIVATE_KEY");

        console2.log("Deploying to Chain ID:", block.chainid);
        console2.log("Deployer:", vm.addr(deployerKey));

        vm.startBroadcast(deployerKey);

        // Deploy PredictionPoolFactory first
        PredictionPoolFactory factory = new PredictionPoolFactory();

        // Deploy ChainlinkAdapterFactory for all networks
        ChainlinkAdapterFactory chainlinkAdapterFactory = new ChainlinkAdapterFactory(address(factory));

        // Deploy HebeswapAdapterFactory only for ETC (Chain ID 61)
        HebeswapAdapterFactory hebeswapAdapterFactory;
        if (block.chainid == 61) {
            hebeswapAdapterFactory = new HebeswapAdapterFactory(address(factory));
            console2.log("ETC detected - deploying HebeswapAdapterFactory");
        } else {
            console2.log("Non-ETC network - skipping HebeswapAdapterFactory");
        }

        vm.stopBroadcast();

        // Log deployment info
        console2.log("=== DEPLOYMENT COMPLETE ===");
        console2.log("PredictionPoolFactory:", address(factory));
        console2.log("ChainlinkAdapterFactory:", address(chainlinkAdapterFactory));
        if (block.chainid == 61) {
            console2.log("HebeswapAdapterFactory:", address(hebeswapAdapterFactory));
        }
        console2.log("Chain ID:", block.chainid);
        console2.log("=== READY FOR FRONTEND INTEGRATION ===");
    }
}
