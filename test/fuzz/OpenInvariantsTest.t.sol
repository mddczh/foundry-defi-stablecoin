//SPDX-License-Identifier: MIT
pragma solidity 0.8.28;
//
//import {Test} from "forge-std/Test.sol";
//import {StdInvariant} from "forge-std/StdInvariant.sol";
//import {DeployDSC} from "../../script/DeployDSC.s.sol";
//import {DSCEngine} from "../../src/DSCEngine.sol";
//import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
//import {HelperConfig} from "../../script/HelperConfig.s.sol";
//import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
//
//contract InvariantsTest is StdInvariant, Test {
//    DeployDSC public deployer;
//    DSCEngine public dsce;
//    DecentralizedStableCoin public dsc;
//    HelperConfig public config;
//    address public wethUsdPriceFeed;
//    address public wbtcUsdPriceFeed;
//    address public weth;
//    address public wbtc;
//
//    function setUp() public {
//        deployer = new DeployDSC();
//        (dsc, dsce, config) = deployer.run();
//        (wethUsdPriceFeed, wbtcUsdPriceFeed, weth, wbtc,) = config.activeNetworkConfig();
//        targetContract(address(dsce));
//    }
//
//    function invariant_protocolMustHaveMoreValueThanTotalSupply() public view {
//        uint256 totalSupply = dsc.totalSupply();
//        uint256 totalWethDeposited = IERC20(weth).balanceOf(address(dsce));
//        uint256 totalWbtcDeposited = IERC20(wbtc).balanceOf(address(dsce));
//        uint256 totalWethValue = dsce.getUsdValue(weth, totalWethDeposited);
//        uint256 totalWbtcValue = dsce.getUsdValue(wbtc, totalWbtcDeposited);
//        assert(totalWethValue + totalWbtcValue >= totalSupply);
//    }
//}
