// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract ERC20MockTest is Test {
    ERC20Mock public token;

    address public owner = makeAddr("owner");
    address public alice = makeAddr("alice");

    string public constant TOKEN_NAME = "Mock Token";
    string public constant TOKEN_SYMBOL = "MOCK";
    uint256 public constant INITIAL_SUPPLY = 0 ether;
    uint256 public constant MINT_AMOUNT = 500 ether;
    uint256 public constant BURN_AMOUNT = 100 ether;
    uint256 public constant TRANSFER_AMOUNT = 50 ether;
    uint256 public constant ALLOWANCE_AMOUNT = 30 ether;

    function setUp() public {
        vm.prank(owner);
        token = new ERC20Mock(TOKEN_NAME, TOKEN_SYMBOL, owner, INITIAL_SUPPLY);
    }

    function test_Constructor() public view {
        assertEq(token.name(), TOKEN_NAME);
        assertEq(token.symbol(), TOKEN_SYMBOL);
        assertEq(token.decimals(), 18);
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.balanceOf(owner), INITIAL_SUPPLY);
    }

    function test_Mint() public {
        uint256 aliceInitialBalance = token.balanceOf(alice);
        uint256 initialTotalSupply = token.totalSupply();

        vm.prank(alice);
        token.mint(alice, MINT_AMOUNT);

        assertEq(token.balanceOf(alice), aliceInitialBalance + MINT_AMOUNT);
        assertEq(token.totalSupply(), initialTotalSupply + MINT_AMOUNT);

        vm.expectEmit(true, true, true, true);
        emit IERC20.Transfer(address(0), alice, MINT_AMOUNT);
        token.mint(alice, MINT_AMOUNT);
    }

    function test_Burn() public {
        vm.prank(alice);
        token.mint(alice, MINT_AMOUNT);

        uint256 aliceInitialBalance = token.balanceOf(alice);
        uint256 initialTotalSupply = token.totalSupply();

        vm.prank(alice);
        token.burn(alice, BURN_AMOUNT);

        assertEq(token.balanceOf(alice), aliceInitialBalance - BURN_AMOUNT);
        assertEq(token.totalSupply(), initialTotalSupply - BURN_AMOUNT);
    }

    function test_TransferInternal() public {
        vm.prank(owner);
        token.mint(owner, MINT_AMOUNT);
        uint256 ownerInitialBalance = token.balanceOf(owner);
        uint256 aliceInitialBalance = token.balanceOf(alice);

        vm.prank(owner);
        vm.expectEmit(true, true, true, true);
        emit IERC20.Transfer(owner, alice, TRANSFER_AMOUNT);
        token.transferInternal(owner, alice, TRANSFER_AMOUNT);

        assertEq(token.balanceOf(owner), ownerInitialBalance - TRANSFER_AMOUNT);
        assertEq(token.balanceOf(alice), aliceInitialBalance + TRANSFER_AMOUNT);
    }

    function test_ApproveInternal() public {
        vm.prank(owner);

        vm.expectEmit(true, true, true, true);
        emit IERC20.Approval(owner, alice, ALLOWANCE_AMOUNT);
        token.approveInternal(owner, alice, ALLOWANCE_AMOUNT);

        assertEq(token.allowance(owner, alice), ALLOWANCE_AMOUNT);
    }
}
