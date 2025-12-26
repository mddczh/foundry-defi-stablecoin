//SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract DecentralizedStableCoinTest is Test {
    DecentralizedStableCoin private dsc;
    address private owner;
    address private user;
    address private anotherUser;
    bool private result;

    function setUp() public {
        owner = makeAddr("owner");
        user = makeAddr("user");
        anotherUser = makeAddr("anotherUser");

        vm.prank(owner);
        dsc = new DecentralizedStableCoin(owner);
    }

    /*//////////////////////////////////////////////////////////////
                          Constructor Tests
    //////////////////////////////////////////////////////////////*/
    function testConstructorSetsCorrectNameAndSymbol() public view {
        assertEq(dsc.name(), "DecentralizedStableCoin");
        assertEq(dsc.symbol(), "DSC");
    }

    function testConstructorSetsCorrectOwner() public view {
        assertEq(dsc.owner(), owner);
    }

    function testConstructorInitialTotalSupplyIsZero() public view {
        assertEq(dsc.totalSupply(), 0);
    }

    /*//////////////////////////////////////////////////////////////
                              Mint Tests
    //////////////////////////////////////////////////////////////*/
    function testMintSuccess() public {
        vm.prank(owner);
        bool success = dsc.mint(user, 1000 ether);

        assertTrue(success);
        assertEq(dsc.balanceOf(user), 1000 ether);
        assertEq(dsc.totalSupply(), 1000 ether);
    }

    function testMintEmitsTransferEvent() public {
        vm.prank(owner);
        vm.expectEmit(true, true, false, true);
        emit IERC20.Transfer(address(0), user, 1000 ether);
        dsc.mint(user, 1000 ether);
    }

    function testMintRevertWhenNotOwner() public {
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        dsc.mint(user, 1000 ether);
    }

    function testMintRevertWhenZeroAddress() public {
        vm.prank(owner);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__NotZeroAddress.selector);
        dsc.mint(address(0), 1000 ether);
    }

    function testMintRevertWhenAmountZero() public {
        vm.prank(owner);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__MustBeMoreThanZero.selector);
        dsc.mint(user, 0);
    }

    function testMintCanMintToOwner() public {
        vm.prank(owner);
        bool success = dsc.mint(owner, 500 ether);

        assertTrue(success);
        assertEq(dsc.balanceOf(owner), 500 ether);
    }

    function testMintMultipleTimes() public {
        vm.startPrank(owner);
        dsc.mint(user, 100 ether);
        dsc.mint(anotherUser, 200 ether);
        dsc.mint(user, 300 ether);
        vm.stopPrank();

        assertEq(dsc.balanceOf(user), 400 ether);
        assertEq(dsc.balanceOf(anotherUser), 200 ether);
        assertEq(dsc.totalSupply(), 600 ether);
    }

    /*//////////////////////////////////////////////////////////////
                              Burn Tests
    //////////////////////////////////////////////////////////////*/
    function testBurnSuccess() public {
        // 先铸造代币
        vm.prank(owner);
        dsc.mint(owner, 1000 ether);

        uint256 initialBalance = dsc.balanceOf(owner);
        uint256 initialSupply = dsc.totalSupply();
        uint256 burnAmount = 500 ether;

        vm.prank(owner);
        dsc.burn(burnAmount);

        assertEq(dsc.balanceOf(owner), initialBalance - burnAmount);
        assertEq(dsc.totalSupply(), initialSupply - burnAmount);
    }

    function testBurnEmitsTransferEvent() public {
        vm.prank(owner);
        dsc.mint(owner, 1000 ether);

        vm.prank(owner);
        vm.expectEmit(true, true, false, true);
        emit IERC20.Transfer(owner, address(0), 500 ether);
        dsc.burn(500 ether);
    }

    function testBurnRevertWhenNotOwner() public {
        vm.prank(owner);
        dsc.mint(user, 1000 ether);

        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, user));
        dsc.burn(500 ether);
    }

    function testBurnRevertWhenAmountZero() public {
        vm.prank(owner);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__MustBeMoreThanZero.selector);
        dsc.burn(0);
    }

    function testBurnRevertWhenBurnAmountExceedsBalance() public {
        vm.prank(owner);
        dsc.mint(owner, 100 ether);

        vm.prank(owner);
        vm.expectRevert(DecentralizedStableCoin.DecentralizedStableCoin__BurnAmountExceedsBalance.selector);
        dsc.burn(200 ether);
    }

    function testBurnEntireBalance() public {
        vm.prank(owner);
        dsc.mint(owner, 777 ether);

        uint256 balance = dsc.balanceOf(owner);
        vm.prank(owner);
        dsc.burn(balance);

        assertEq(dsc.balanceOf(owner), 0);
        assertEq(dsc.totalSupply(), 0);
    }

    function testBurnMultipleTimes() public {
        vm.prank(owner);
        dsc.mint(owner, 1000 ether);

        vm.startPrank(owner);
        dsc.burn(100 ether);
        dsc.burn(200 ether);
        dsc.burn(300 ether);
        vm.stopPrank();

        assertEq(dsc.balanceOf(owner), 400 ether);
        assertEq(dsc.totalSupply(), 400 ether);
    }

    /*//////////////////////////////////////////////////////////////
                             ERC20 Tests
    //////////////////////////////////////////////////////////////*/
    function testTransferSuccess() public {
        vm.prank(owner);
        dsc.mint(user, 1000 ether);

        vm.prank(user);
        bool success = dsc.transfer(anotherUser, 500 ether);

        assertTrue(success);
        assertEq(dsc.balanceOf(user), 500 ether);
        assertEq(dsc.balanceOf(anotherUser), 500 ether);
    }

    function testTransferRevertWhenInsufficientBalance() public {
        vm.prank(owner);
        dsc.mint(user, 100 ether);

        vm.prank(user);
        vm.expectRevert(
            abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, user, 100 ether, 200 ether)
        );
        result = dsc.transfer(anotherUser, 200 ether);
        assertFalse(result);
    }

    function testApproveAndTransferFromSuccess() public {
        vm.prank(owner);
        dsc.mint(user, 1000 ether);

        vm.prank(user);
        dsc.approve(anotherUser, 500 ether);

        vm.prank(anotherUser);
        bool success = dsc.transferFrom(user, anotherUser, 500 ether);

        assertTrue(success);
        assertEq(dsc.balanceOf(user), 500 ether);
        assertEq(dsc.balanceOf(anotherUser), 500 ether);
        assertEq(dsc.allowance(user, anotherUser), 0);
    }

    /*//////////////////////////////////////////////////////////////
                            Edge Case Test
    //////////////////////////////////////////////////////////////*/
    function testMintMaxUint256() public {
        vm.prank(owner);
        bool success = dsc.mint(user, type(uint256).max);

        assertTrue(success);
        assertEq(dsc.balanceOf(user), type(uint256).max);
        assertEq(dsc.totalSupply(), type(uint256).max);
    }

    function testBurnOneWei() public {
        vm.prank(owner);
        dsc.mint(owner, 1);

        vm.prank(owner);
        dsc.burn(1);

        assertEq(dsc.balanceOf(owner), 0);
        assertEq(dsc.totalSupply(), 0);
    }

    function testMintOneWei() public {
        vm.prank(owner);
        bool success = dsc.mint(user, 1);

        assertTrue(success);
        assertEq(dsc.balanceOf(user), 1);
        assertEq(dsc.totalSupply(), 1);
    }

    /*//////////////////////////////////////////////////////////////
                          Integration Tests
    //////////////////////////////////////////////////////////////*/
    function testCompleteFlowMintTransferBurn() public {
        // 1. 所有者铸造代币
        vm.prank(owner);
        dsc.mint(owner, 1000 ether);
        assertEq(dsc.balanceOf(owner), 1000 ether);

        // 2. 所有者转账给用户
        vm.prank(owner);
        result = dsc.transfer(user, 300 ether);
        assertTrue(result);
        assertEq(dsc.balanceOf(owner), 700 ether);
        assertEq(dsc.balanceOf(user), 300 ether);

        // 3. 用户转账给另一个用户
        vm.prank(user);
        result = dsc.transfer(anotherUser, 100 ether);
        assertTrue(result);
        assertEq(dsc.balanceOf(user), 200 ether);
        assertEq(dsc.balanceOf(anotherUser), 100 ether);

        // 4. 所有者销毁部分代币
        vm.prank(owner);
        dsc.burn(200 ether);
        assertEq(dsc.balanceOf(owner), 500 ether);
        assertEq(dsc.totalSupply(), 800 ether); // 1000 - 200 = 800

        // 5. 铸造更多代币
        vm.prank(owner);
        dsc.mint(anotherUser, 500 ether);
        assertEq(dsc.balanceOf(anotherUser), 600 ether);
        assertEq(dsc.totalSupply(), 1300 ether);
    }

    function testAllowanceAndTransferFromComplexScenario() public {
        vm.prank(owner);
        dsc.mint(user, 1000 ether);

        // 用户授权另一个用户使用 300 ether
        vm.prank(user);
        dsc.approve(anotherUser, 300 ether);
        assertEq(dsc.allowance(user, anotherUser), 300 ether);

        // 另一个用户转移 200 ether
        vm.prank(anotherUser);
        result = dsc.transferFrom(user, anotherUser, 200 ether);
        assertTrue(result);
        assertEq(dsc.balanceOf(user), 800 ether);
        assertEq(dsc.balanceOf(anotherUser), 200 ether);
        assertEq(dsc.allowance(user, anotherUser), 100 ether);

        // 用户增加授权
        vm.prank(user);
        dsc.approve(anotherUser, 500 ether);
        assertEq(dsc.allowance(user, anotherUser), 500 ether);

        // 另一个用户转移剩余授权
        vm.prank(anotherUser);
        result = dsc.transferFrom(user, owner, 500 ether);
        assertTrue(result);
        assertEq(dsc.balanceOf(user), 300 ether);
        assertEq(dsc.balanceOf(owner), 500 ether);
        assertEq(dsc.allowance(user, anotherUser), 0);
    }
}
