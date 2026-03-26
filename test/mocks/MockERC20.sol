// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract MockERC20 is ERC20, Ownable {
    // Events
    event Minted(address indexed to, uint256 amount);
    event Burned(address indexed from, uint256 amount);

    // Decimals (default to 18, like most ERC20 tokens)
    uint8 private immutable _decimals;

    // Minter and burner roles
    address public minter;
    address public burner;

    // MockERC20.sol
    constructor(string memory name, string memory symbol, uint8 decimals_) ERC20(name, symbol) Ownable(msg.sender) {
        _decimals = decimals_;
        minter = msg.sender;
        burner = msg.sender;
    }

    // Set the minter address (only owner can call this)
    function setMinter(address newMinter) external onlyOwner {
        if (newMinter == address(0)) {
            revert("MockERC20: Invalid minter address");
        }
        minter = newMinter;
    }

    // Set the burner address (only owner can call this)
    function setBurner(address newBurner) external onlyOwner {
        if (newBurner == address(0)) {
            revert("MockERC20: Invalid burner address");
        }
        burner = newBurner;
    }

    // Mint tokens (only minter can call this)
    function mint(address to, uint256 amount) external {
        if (msg.sender != minter) {
            revert("MockERC20: Only minter can mint");
        }
        _mint(to, amount);
        emit Minted(to, amount);
    }

    // Burn tokens (only burner can call this)
    function burn(address from, uint256 amount) external {
        if (msg.sender != burner) {
            revert("MockERC20: Only burner can burn");
        }
        _burn(from, amount);
        emit Burned(from, amount);
    }

    // Override decimals to return the custom value
    function decimals() public view override returns (uint8) {
        return _decimals;
    }
}
