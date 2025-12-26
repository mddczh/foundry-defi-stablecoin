// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";

contract DeployDSCTest is Test {
    DeployDSC public deployer;
    DecentralizedStableCoin public dsc;
    DSCEngine public dscEngine;
    HelperConfig public helperConfig;

    uint256 public constant ANVIL_CHAIN_ID = 31337;
    uint256 public constant SEPOLIA_CHAIN_ID = 11155111;
    address public constant SEPOLIA_WETH_USD_FEED = 0x694AA1769357215DE4FAC081bf1f309aDC325306;
    address public constant SEPOLIA_WBTC_USD_FEED = 0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43;
    address public constant SEPOLIA_WETH = 0xdd13E55209Fd76AfE204dBda4007C227904f0a81;
    address public constant SEPOLIA_WBTC = 0x8f3Cf7ad23Cd3CaDbD9735AFf958023239c6A063;
    uint256 public constant TEST_PRIVATE_KEY = 0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef;

    function setUp() public {
        vm.chainId(SEPOLIA_CHAIN_ID);
        vm.setEnv("PRIVATE_KEY", vm.toString(TEST_PRIVATE_KEY));
    }

    function test_Run_DeploysContracts() public {
        deployer = new DeployDSC();
        (dsc, dscEngine, helperConfig) = deployer.run();

        // HelperConfig
        (address wethUsdPriceFeed, address wbtcUsdPriceFeed, address weth, address wbtc, uint256 deployerKey) =
            helperConfig.activeNetworkConfig();
        assertEq(wethUsdPriceFeed, SEPOLIA_WETH_USD_FEED);
        assertEq(wbtcUsdPriceFeed, SEPOLIA_WBTC_USD_FEED);
        assertEq(weth, SEPOLIA_WETH);
        assertEq(wbtc, SEPOLIA_WBTC);
        assertEq(deployerKey, TEST_PRIVATE_KEY);

        // DSC
        assertEq(dsc.owner(), address(dscEngine));
        assertEq(dsc.name(), "DecentralizedStableCoin");
        assertEq(dsc.symbol(), "DSC");
        assertEq(dsc.decimals(), 18);

        // DSCEngine
        assertEq(dscEngine.getDsc(), address(dsc));
        address[] memory tokens = dscEngine.getCollateralTokens();
        assertEq(tokens[0], SEPOLIA_WETH);
        assertEq(tokens[1], SEPOLIA_WBTC);
        assertEq(dscEngine.getCollateralTokenPriceFeed(SEPOLIA_WETH), SEPOLIA_WETH_USD_FEED);
        assertEq(dscEngine.getCollateralTokenPriceFeed(SEPOLIA_WBTC), SEPOLIA_WBTC_USD_FEED);
    }

    function test_Deployment_OnAnvil() public {
        vm.chainId(ANVIL_CHAIN_ID);
        deployer = new DeployDSC();

        (dsc, dscEngine, helperConfig) = deployer.run();

        assertTrue(address(dsc) != address(0));
        assertTrue(address(dscEngine) != address(0));
        assertTrue(address(helperConfig) != address(0));

        (address wethUsdPriceFeed, address wbtcUsdPriceFeed, address weth, address wbtc, uint256 deployerKey) =
            helperConfig.activeNetworkConfig();
        assertTrue(wethUsdPriceFeed != address(0));
        assertTrue(wbtcUsdPriceFeed != address(0));
        assertTrue(weth != address(0));
        assertTrue(wbtc != address(0));
        assertEq(deployerKey, helperConfig.DEFAULT_ANVIL_PRIVATE_KEY());
    }

    function test_RepeatedDeployment() public {
        deployer = new DeployDSC();
        (DecentralizedStableCoin dsc1, DSCEngine dscEngine1,) = deployer.run();

        deployer = new DeployDSC();
        (DecentralizedStableCoin dsc2, DSCEngine dscEngine2,) = deployer.run();

        // 应该部署到不同的地址
        assertTrue(address(dsc1) != address(dsc2));
        assertTrue(address(dscEngine1) != address(dscEngine2));
    }
}
