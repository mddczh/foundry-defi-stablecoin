// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {MockMintAlwaysFailed} from "../mocks/MockMintAlwaysFailed.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract MockMintAlwaysFailedTest is Test {
    MockMintAlwaysFailedTestWrapper public token;
    address public owner = makeAddr("owner");
    address public alice = makeAddr("alice");

    uint256 public constant INITIAL_SUPPLY = 0;
    uint256 public constant MINT_AMOUNT = 500 ether;
    uint256 public constant BURN_AMOUNT = 100 ether;

    function setUp() public {
        vm.prank(owner);
        token = new MockMintAlwaysFailedTestWrapper(owner);
    }

    function test_Constructor() public view {
        assertEq(token.name(), "DecentralizedStableCoin");
        assertEq(token.symbol(), "DSC");
        assertEq(token.totalSupply(), INITIAL_SUPPLY);
        assertEq(token.owner(), owner);
        assertEq(token.balanceOf(owner), 0);
    }

    function test_Mint_AlwaysReturnsFalse() public {
        vm.prank(owner);
        bool result = token.mint(alice, MINT_AMOUNT);

        assertFalse(result, "Mint should always return false");
    }

    function test_Mint_ZeroAddress() public {
        vm.prank(owner);
        vm.expectRevert(MockMintAlwaysFailed.DecentralizedStableCoin__NotZeroAddress.selector);
        token.mint(address(0), MINT_AMOUNT);
    }

    function test_Mint_ZeroAmount() public {
        vm.prank(owner);
        vm.expectRevert(MockMintAlwaysFailed.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector);
        token.mint(alice, 0);
    }

    function test_Burn() public {
        // 由于 mint 失败，我们需要通过其他方式给用户一些代币来测试 burn
        // 这里我们直接使用 _mint 内部函数（通过继承）来设置初始余额
        vm.prank(owner);

        vm.expectEmit(true, true, false, true);
        emit IERC20.Transfer(address(0), owner, MINT_AMOUNT);
        token.testMint(owner, MINT_AMOUNT);

        uint256 initialBalance = token.balanceOf(owner);
        uint256 initialTotalSupply = token.totalSupply();

        vm.prank(owner);
        token.burn(BURN_AMOUNT);

        assertEq(token.balanceOf(owner), initialBalance - BURN_AMOUNT);
        assertEq(token.totalSupply(), initialTotalSupply - BURN_AMOUNT);
    }

    function test_Burn_ZeroAmount() public {
        vm.prank(owner);
        vm.expectRevert(MockMintAlwaysFailed.DecentralizedStableCoin__AmountMustBeMoreThanZero.selector);
        token.burn(0);
    }

    function test_Burn_InsufficientBalance() public {
        uint256 ownerBalance = token.balanceOf(owner);

        vm.prank(owner);
        vm.expectRevert(MockMintAlwaysFailed.DecentralizedStableCoin__BurnAmountExceedsBalance.selector);
        token.burn(ownerBalance + 1);
    }

    function test_Mint_OnlyOwner() public {
        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        token.mint(alice, MINT_AMOUNT);
    }

    // 测试只有所有者可以调用 burn
    function test_Burn_OnlyOwner() public {
        vm.prank(owner);
        token.testMint(owner, MINT_AMOUNT);

        vm.prank(alice);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, alice));
        token.burn(BURN_AMOUNT);
    }
}

// 创建一个可以访问内部函数的测试包装合约
contract MockMintAlwaysFailedTestWrapper is MockMintAlwaysFailed {
    constructor(address initialOwner) MockMintAlwaysFailed(initialOwner) {}

    function testMint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
