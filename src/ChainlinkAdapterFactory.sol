// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "./oracles/ChainlinkOracle.sol";
import "./interfaces/IAdapterFactory.sol";

contract ChainlinkAdapterFactory is IAdapterFactory {
    address public immutable poolFactory;
    mapping(address => address) public priceFeedToAdapter;

    event AdapterCreated(address indexed priceFeed, address indexed adapter);

    constructor(address _poolFactory) {
        poolFactory = _poolFactory;
    }

    /// @notice Creates oracle adapter from encoded parameters (IAdapterFactory implementation)
    function createAdapter(bytes memory params) external override returns (address adapter) {
        address priceFeed = abi.decode(params, (address));
        return _createAdapter(priceFeed);
    }

    /// @notice Creates oracle adapter with explicit parameter (backward compatible)
    function createAdapter(address priceFeed) external returns (address adapter) {
        return _createAdapter(priceFeed);
    }

    /// @dev Internal function to create or return existing adapter
    function _createAdapter(address priceFeed) internal returns (address adapter) {
        if (priceFeedToAdapter[priceFeed] != address(0)) {
            return priceFeedToAdapter[priceFeed];
        }

        adapter = address(new ChainlinkOracle(priceFeed));
        priceFeedToAdapter[priceFeed] = adapter;

        (bool success,) = poolFactory.call(abi.encodeWithSignature("registerOracle(address)", adapter));
        require(success, "Failed to register oracle");

        emit AdapterCreated(priceFeed, adapter);
    }

    function getAdapter(address priceFeed) external view returns (address) {
        return priceFeedToAdapter[priceFeed];
    }
}
