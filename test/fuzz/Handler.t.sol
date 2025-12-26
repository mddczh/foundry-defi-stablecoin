// SPDX-License-Identifier: MIT

pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";

contract Handler is Test {
    DSCEngine public dsce;
    DecentralizedStableCoin public dsc;
    ERC20Mock public weth;
    ERC20Mock public wbtc;

    uint256 public constant MAX_DEPOSIT_SIZE = type(uint96).max;
    uint256 public timesMintIsCalled;
    uint256 public timesRedeemIsCalled;
    uint256 public timesRedeemIsCalled2;

    address[] public usersWithCollateralDeposited;

    MockV3Aggregator public ethUsdPriceFeed;

    constructor(DSCEngine _dsce, DecentralizedStableCoin _dsc) {
        dsce = _dsce;
        dsc = _dsc;

        address[] memory collateralTokens = dsce.getCollateralTokens();
        weth = ERC20Mock(collateralTokens[0]);
        wbtc = ERC20Mock(collateralTokens[1]);

        ethUsdPriceFeed = MockV3Aggregator(dsce.getCollateralTokenPriceFeed(address(weth)));
    }

    // 模拟价格变化，如果抵押品价格剧烈波动，这种安全缓冲将受到威胁
    // ⚠️ 这个函数会破坏我们的 invariant 测试！
    //    function updateCollateralPrice(uint96 newPrice) public {
    //        int256 newPriceInt = int256(uint256(newPrice));
    //        ethUsdPriceFeed.updateAnswer(newPriceInt);
    //    }

    function depositCollateral(uint256 collateralSeed, uint256 amountCollateral) public {
        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);
        amountCollateral = bound(amountCollateral, 1, MAX_DEPOSIT_SIZE);
        vm.startPrank(msg.sender);
        collateral.mint(msg.sender, amountCollateral);
        collateral.approve(address(dsce), amountCollateral);
        dsce.depositCollateral(address(collateral), amountCollateral);
        vm.stopPrank();
        usersWithCollateralDeposited.push(msg.sender);
    }

    function redeemCollateral(
        uint256 collateralSeed,
        /**
         * uint256 userSeed,
         */
        uint256 amountCollateral
    ) public {
        //        if (usersWithCollateralDeposited.length == 0) {
        //            return;
        //        }
        //        address user = _getUserFromSeed(userSeed);

        ERC20Mock collateral = _getCollateralFromSeed(collateralSeed);
        uint256 maxCollateralToRedeem = dsce.getCollateralBalanceOfUser(msg.sender, address(collateral));
        amountCollateral = bound(amountCollateral, 0, maxCollateralToRedeem);
        timesRedeemIsCalled++;
        if (amountCollateral == 0) {
            return;
        }
        timesRedeemIsCalled2++;
        //        vm.prank(user);
        vm.prank(msg.sender);
        dsce.redeemCollateral(address(collateral), amountCollateral);
    }

    function mintDsc(uint256 userSeed, uint256 amountDsc) public {
        if (usersWithCollateralDeposited.length == 0) {
            return;
        }
        address user = _getUserFromSeed(userSeed);

        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(user);
        uint256 maxDscToMint = collateralValueInUsd * 50 / 100 - totalDscMinted;
        amountDsc = bound(amountDsc, 0, maxDscToMint);

        if (amountDsc == 0) {
            return;
        }
        vm.prank(user);
        dsce.mintDsc(amountDsc);
        timesMintIsCalled++;
    }

    function _getCollateralFromSeed(uint256 collateralSeed) private view returns (ERC20Mock) {
        return (collateralSeed % 2 == 0) ? weth : wbtc;
    }

    function _getUserFromSeed(uint256 userSeed) private view returns (address) {
        return (usersWithCollateralDeposited[userSeed % usersWithCollateralDeposited.length]);
    }
}
