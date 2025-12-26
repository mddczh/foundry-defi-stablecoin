// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {Test} from "forge-std/Test.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";

contract HelperConfigTest is Test {
    HelperConfig public helperConfig;

    // Sepolia 测试网络ID
    uint256 public constant SEPOLIA_CHAIN_ID = 11155111;
    uint256 public constant ANVIL_CHAIN_ID = 31337;

    // Sepolia 实际地址
    address public constant SEPOLIA_WETH_USD_FEED = 0x694AA1769357215DE4FAC081bf1f309aDC325306;
    address public constant SEPOLIA_WBTC_USD_FEED = 0x1b44F3514812d835EB1BDB0acB33d3fA3351Ee43;
    address public constant SEPOLIA_WETH = 0xdd13E55209Fd76AfE204dBda4007C227904f0a81;
    address public constant SEPOLIA_WBTC = 0x8f3Cf7ad23Cd3CaDbD9735AFf958023239c6A063;

    // 测试私钥
    uint256 public constant TEST_PRIVATE_KEY = 0x1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef;

    function setUp() public {
        // 设置默认环境变量，避免测试失败
        vm.setEnv("PRIVATE_KEY", vm.toString(TEST_PRIVATE_KEY));
    }

    function test_Constructor_Sepolia() public {
        vm.chainId(SEPOLIA_CHAIN_ID);

        helperConfig = new HelperConfig();

        (address wethUsdPriceFeed, address wbtcUsdPriceFeed, address weth, address wbtc, uint256 deployerKey) =
            helperConfig.activeNetworkConfig();
        assertEq(wethUsdPriceFeed, SEPOLIA_WETH_USD_FEED);
        assertEq(wbtcUsdPriceFeed, SEPOLIA_WBTC_USD_FEED);
        assertEq(weth, SEPOLIA_WETH);
        assertEq(wbtc, SEPOLIA_WBTC);
        assertEq(deployerKey, TEST_PRIVATE_KEY);
    }

    function test_Constructor_Anvil() public {
        vm.chainId(ANVIL_CHAIN_ID);

        helperConfig = new HelperConfig();
        (address wethUsdPriceFeed, address wbtcUsdPriceFeed, address weth, address wbtc, uint256 deployerKey) =
            helperConfig.activeNetworkConfig();

        // 检查 Mock 合约地址不为零地址
        assertTrue(wethUsdPriceFeed != address(0));
        assertTrue(wbtcUsdPriceFeed != address(0));
        assertTrue(weth != address(0));
        assertTrue(wbtc != address(0));
        assertEq(deployerKey, helperConfig.DEFAULT_ANVIL_PRIVATE_KEY());

        // 验证 Mock 合约的功能
        MockV3Aggregator ethPriceFeed = MockV3Aggregator(wethUsdPriceFeed);
        assertEq(ethPriceFeed.decimals(), helperConfig.DECIMALS());
        (, int256 ethAnswer,,,) = ethPriceFeed.latestRoundData();
        assertEq(ethAnswer, helperConfig.ETH_USD_PRICE());

        MockV3Aggregator btcPriceFeed = MockV3Aggregator(wbtcUsdPriceFeed);
        assertEq(btcPriceFeed.decimals(), helperConfig.DECIMALS());
        (, int256 btcAnswer,,,) = btcPriceFeed.latestRoundData();
        assertEq(btcAnswer, helperConfig.BTC_USD_PRICE());

        // 验证 ERC20 Mock 合约
        ERC20Mock wethMock = ERC20Mock(weth);
        assertEq(wethMock.balanceOf(address(this)), 1000e8); // 部署者是当前测试合约
        assertEq(wethMock.symbol(), "WEHT");

        ERC20Mock wbtcMock = ERC20Mock(wbtc);
        assertEq(wbtcMock.symbol(), "WBTC");
    }

    function test_GetOrCreateAnvilEthConfig_ReuseExisting() public {
        vm.chainId(ANVIL_CHAIN_ID);

        helperConfig = new HelperConfig();
        (address wethUsdPriceFeed, address wbtcUsdPriceFeed, address weth, address wbtc, uint256 deployerKey) =
            helperConfig.activeNetworkConfig();

        HelperConfig.NetworkConfig memory config = helperConfig.getOrCreateAnvilEthConfig();
        assertEq(wethUsdPriceFeed, config.wethUsdPriceFeed);
        assertEq(wbtcUsdPriceFeed, config.wbtcUsdPriceFeed);
        assertEq(weth, config.weth);
        assertEq(wbtc, config.wbtc);
        assertEq(deployerKey, config.deployerKey);
    }
}
