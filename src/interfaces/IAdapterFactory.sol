// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

/// @notice Generic interface for oracle adapter factories
/// @dev All adapter factories must implement this to work with PredictionPoolFactory
interface IAdapterFactory {
    function createAdapter(bytes memory params) external returns (address adapter);
}
