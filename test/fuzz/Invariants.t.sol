// SPDX-License-Identifier: MIT

pragma solidity 0.8.28;

import {Test, console} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {Handler} from "./Handler.t.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract Invariants is StdInvariant, Test {
    DeployDSC public deployer;
    DSCEngine public dsce;
    DecentralizedStableCoin public dsc;
    HelperConfig public helperConfig;
    Handler public handler;
    address public wethUsdPriceFeed;
    address public wbtcUsdPriceFeed;
    address public weth;
    address public wbtc;

    function setUp() public {
        deployer = new DeployDSC();
        (dsc, dsce, helperConfig) = deployer.run();
        (wethUsdPriceFeed, wbtcUsdPriceFeed, weth, wbtc,) = helperConfig.activeNetworkConfig();
        handler = new Handler(dsce, dsc);
        targetContract(address(handler));
    }

    function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
        uint256 totalSupply = dsc.totalSupply();
        uint256 totalWethDeposited = IERC20(weth).balanceOf(address(dsce));
        uint256 totalWbtcDeposited = IERC20(wbtc).balanceOf(address(dsce));
        uint256 totalWethValue = dsce.getUsdValue(weth, totalWethDeposited);
        uint256 totalWbtcValue = dsce.getUsdValue(wbtc, totalWbtcDeposited);
        console.log("Total Supply: ", totalSupply);
        console.log("Times Mint Is Called: ", handler.timesMintIsCalled());
        console.log("Times Redeem Is Called: ", handler.timesRedeemIsCalled());
        console.log("Weth Value: ", totalWethValue);
        console.log("Wbtc Value: ", totalWbtcValue);
        console.log("Weth Deposited: ", totalWethDeposited);
        console.log("Wbtc Deposited: ", totalWbtcDeposited);
        assert(totalWethValue + totalWbtcValue >= totalSupply);
    }

    function invariant_gettersShouldNotRevert() public view {
        address user = address(1);
        dsce.getAccountInformation(user);
        dsce.getAccountCollateralValue(user);
        dsce.getAdditionalFeedPrecision();
        dsce.getCollateralBalanceOfUser(user, weth);
        dsce.getCollateralTokens();
        dsce.getCollateralTokenPriceFeed(weth);
        dsce.getDscMintedByUser(user);
        dsce.getDsc();
        dsce.getHealthFactor(user);
        dsce.getLiquidationThreshold();
        dsce.getLiquidationBonus();
        dsce.getLiquidationPrecision();
        dsce.getMinHealthFactor();
        dsce.getPrecision();
        dsce.getTokenAmountFromUsd(weth, 2000);
        dsce.getUsdValue(weth, 1e18);
    }
}
