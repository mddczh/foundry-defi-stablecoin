// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {MockTransferFromAlwaysFailed} from "../mocks/MockTransferFromAlwaysFailed.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract MockTransferFromAlwaysFailedTest is Test {
    MockTransferFromAlwaysFailed public token;
    address public owner = makeAddr("owner");
    address public alice = makeAddr("alice");

    uint256 public constant INITIAL_SUPPLY = 0;
    uint256 public constant MINT_AMOUNT = 500 ether;
    uint256 public constant BURN_AMOUNT = 100 ether;
    uint256 public constant TRANSFER_AMOUNT = 50 ether;

    function setUp() public {
        vm.prank(owner);
        token = new MockTransferFromAlwaysFailed(owner);
    }

    function test_Constructor() public view {
        assertEq(token.name(), "DecentralizedStableCoin");
        assertEq(token.symbol(), "DSC");
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.owner(), owner);
        assertEq(token.balanceOf(owner), 0);
    }

    function test_TransferFrom_AlwaysReturnsFalse() public {
        vm.prank(owner);
        token.mint(owner, MINT_AMOUNT);

        vm.prank(owner);
        bool result = token.transferFrom(owner, alice, TRANSFER_AMOUNT);
        assertFalse(result, "TransferFrom should always return false");
    }

    function test_Mint() public {
        vm.prank(owner);

        vm.expectEmit(true, true, false, true);
        emit IERC20.Transfer(address(0), owner, MINT_AMOUNT);
        token.mint(owner, MINT_AMOUNT);
    }

    function test_Burn() public {
        vm.prank(owner);

        token.mint(owner, MINT_AMOUNT);

        uint256 initialBalance = token.balanceOf(owner);
        uint256 initialTotalSupply = token.totalSupply();

        vm.prank(owner);
        token.burn(BURN_AMOUNT);

        assertEq(token.balanceOf(owner), initialBalance - BURN_AMOUNT);
        assertEq(token.totalSupply(), initialTotalSupply - BURN_AMOUNT);
    }

    function test_Burn_ZeroAmount() public {
        vm.prank(owner);
        vm.expectRevert(MockTransferFromAlwaysFailed.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector);
        token.burn(0);
    }

    function test_Burn_InsufficientBalance() public {
        uint256 ownerBalance = token.balanceOf(owner);

        vm.prank(owner);
        vm.expectRevert(MockTransferFromAlwaysFailed.DecentralizedStableCoin__BurnAmountExceedsBalance.selector);
        token.burn(ownerBalance + 1);
    }

    function test_Mint_OnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        token.mint(alice, MINT_AMOUNT);
    }

    function test_Burn_OnlyOwner() public {
        vm.prank(owner);
        token.mint(owner, MINT_AMOUNT);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        token.burn(BURN_AMOUNT);
    }
}
