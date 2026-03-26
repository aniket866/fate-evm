// SPDX-License-Identifier: AEL
pragma solidity ^0.8.19;

import "./oracles/HebeswapOracle.sol";
import "./interfaces/IAdapterFactory.sol";

contract HebeswapAdapterFactory is IAdapterFactory {
    address public immutable poolFactory;
    mapping(bytes32 => address) public pairToAdapter;

    event AdapterCreated(bytes32 indexed pairKey, address indexed adapter);

    constructor(address _poolFactory) {
        poolFactory = _poolFactory;
    }

    /// @notice Creates oracle adapter from encoded parameters (IAdapterFactory implementation)
    function createAdapter(bytes memory params) external override returns (address adapter) {
        (address pair, address baseToken, address quoteToken) = abi.decode(params, (address, address, address));
        return _createAdapter(pair, baseToken, quoteToken);
    }

    /// @notice Creates oracle adapter with explicit parameters (backward compatible)
    function createAdapter(address pair, address baseToken, address quoteToken) external returns (address adapter) {
        return _createAdapter(pair, baseToken, quoteToken);
    }

    /// @dev Internal function to create or return existing adapter
    function _createAdapter(address pair, address baseToken, address quoteToken) internal returns (address adapter) {
        bytes32 pairKey = keccak256(abi.encodePacked(pair, baseToken, quoteToken));

        if (pairToAdapter[pairKey] != address(0)) {
            return pairToAdapter[pairKey];
        }

        adapter = address(new HebeswapOracle(pair, baseToken, quoteToken));
        pairToAdapter[pairKey] = adapter;

        (bool success,) = poolFactory.call(abi.encodeWithSignature("registerOracle(address)", adapter));
        require(success, "Failed to register oracle");

        emit AdapterCreated(pairKey, adapter);
    }

    function getAdapter(address pair, address baseToken, address quoteToken) external view returns (address) {
        bytes32 pairKey = keccak256(abi.encodePacked(pair, baseToken, quoteToken));
        return pairToAdapter[pairKey];
    }
}
