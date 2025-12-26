// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";

import {DeployDSC} from "../../script/DeployDSC.s.sol";
import {DecentralizedStableCoin} from "../../src/DecentralizedStableCoin.sol";
import {DSCEngine} from "../../src/DSCEngine.sol";
import {HelperConfig} from "../../script/HelperConfig.s.sol";
import {ERC20Mock} from "../mocks/ERC20Mock.sol";
//import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {MockMintAlwaysFailed} from "../mocks/MockMintAlwaysFailed.sol";
import {MockTransferFromAlwaysFailed} from "../mocks/MockTransferFromAlwaysFailed.sol";
import {MockTransferAlwaysFailed} from "../mocks/MockTransferAlwaysFailed.sol";
//import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";

contract DSCEngineTest is Test {
    DeployDSC public deployer;
    DecentralizedStableCoin public dsc;
    DSCEngine public dsce;
    HelperConfig public helperConfig;

    // mock transferFrom/transfer 失败的 ERC20 token
    DSCEngine public mockDsce;
    MockMintAlwaysFailed public mockMintFailed;
    MockTransferFromAlwaysFailed public mockTransferFromFailed;
    MockTransferAlwaysFailed public mockTransferFailed;

    address public weth;
    address public wbtc;
    address public ethUsdPriceFeed;
    address public btcUsdPriceFeed;

    address public user = makeAddr("user");
    address public liquidatedUser = makeAddr("liquidatedUser");
    uint256 public constant STARTING_ERC20_BALANCE = 10 ether;
    uint256 public constant AMOUNT_COLLATERAL = 10 ether; // 1 weth = $2000, callateral value = $20,000, threshold value = $10000
    uint256 public constant AMOUNT_MINT = 10000 * 1e18; // if collateral amount = 10, health factor = 1e18
    uint256 public constant AMOUNT_REDEEM = 5 ether;
    uint256 public constant AMOUNT_BURN = 5000 * 1e18;
    uint256 public constant AMOUNT_LIQUIDATE = 5000 * 1e18;
    // 1.user
    // weth amount = 10
    // weth price = $2000
    // collateral value = $20000
    // threshold value = $10000
    // minted dsc = $10000
    // health factor = 1
    // 2.liquidated user
    // weth price =  $2000 => $1800
    // collateral value = $18000
    // threshold value = $9000
    // health factor = $9000 / $10000 = 0.9
    // 3.liquidate
    // liquidate: $5000 dsc
    // minted dsc = $10000 - $5000 = $5000
    // collateral value = $18000 - $5000 * 1.1 = $12500
    // threshold value = $12500 * 0.5 = $6250
    // health factor = $6250 / $5000 = 1.25
    // 4.liquidator
    // collateral value = $18000
    // minted dsc = $10000
    // health factor = $18000 * 0.5 / $10000 = 0.9

    address[] public tokenAddresses;
    address[] public priceFeedAddresses;

    modifier depositedCollateral() {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    modifier mintDsc() {
        vm.startPrank(user);
        dsce.mintDsc(AMOUNT_MINT);
        vm.stopPrank();
        _;
    }

    modifier liquidatedUserSetUp() {
        vm.startPrank(liquidatedUser);
        ERC20Mock(weth).mint(liquidatedUser, STARTING_ERC20_BALANCE);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        dsce.mintDsc(AMOUNT_MINT);
        // collateral 10 ether
        // => weth price $2000
        // => value $20,000
        // => threshold value $10,000
        // => mint 10000 dsc
        // => health factor 1
        // => now decrease weth price to $1800, wbtc = $1800
        // 修改 s_priceFeeds，将 weth 对应的 priceFeed 修改为 wbtc 的 priceFeed，来模拟价格变化
        // 1.在命令行使用 forge inspect DSCEngine storageLayout 查看 s_priceFeeds 的 slot 为 1
        // 2.先计算 s_priceFeeds[weth] 的 slot
        bytes32 slot = bytes32(uint256(keccak256(abi.encode(weth, uint256(1)))));
        // 3.验证是否正确
        //        console.log("ethUsdPriceFeed: ", ethUsdPriceFeed);
        //        console.log("btcUsdPriceFeed: ", btcUsdPriceFeed);
        bytes32 currentValue = vm.load(address(dsce), bytes32(slot));
        //        console.log("currentValue: ", address(uint160(uint256(currentValue))));
        // 4.将 s_priceFeeds[weth] 的值改为 wbtc 的 priceFeed
        vm.store(address(dsce), slot, bytes32(uint256(uint160(btcUsdPriceFeed))));
        bytes32 newValue = vm.load(address(dsce), bytes32(slot));
        //        console.log("newValue: ", address(uint160(uint256(newValue))));
        // => value $10,000
        // => threshold value $5,000
        // => health factor 5e17, borken
        // 或者不修改 slot，直接修改 ethUsdPriceFeed 合约的价格
        // MockV3Aggregator(ethUsdPriceFeed).updateAnswer(1800e8);
        vm.stopPrank();
        _;
    }

    modifier mockCollateralTokenAlwaysFailedSetup() {
        address owner = msg.sender;
        vm.startPrank(owner);
        mockTransferFromFailed = new MockTransferFromAlwaysFailed(owner);
        mockTransferFailed = new MockTransferAlwaysFailed(owner);
        tokenAddresses = [address(mockTransferFromFailed), address(mockTransferFailed)];
        priceFeedAddresses = [ethUsdPriceFeed, ethUsdPriceFeed];
        mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
        mockTransferFromFailed.mint(user, STARTING_ERC20_BALANCE);
        mockTransferFailed.mint(user, STARTING_ERC20_BALANCE);
        vm.stopPrank();
        _;
    }

    modifier mockDscMintAlwaysFailedSetup() {
        address owner = msg.sender;
        vm.startPrank(owner);
        tokenAddresses = [weth];
        priceFeedAddresses = [ethUsdPriceFeed];
        mockMintFailed = new MockMintAlwaysFailed(owner);
        mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(mockMintFailed));
        mockMintFailed.transferOwnership(address(mockDsce));
        vm.stopPrank();

        vm.startPrank(user);
        ERC20Mock(weth).approve(address(mockDsce), AMOUNT_COLLATERAL);
        mockDsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
        _;
    }

    modifier mockDscTransferFromAlwaysFailedSetup() {
        address owner = msg.sender;
        vm.startPrank(owner);
        tokenAddresses = [weth];
        priceFeedAddresses = [ethUsdPriceFeed];
        mockTransferFromFailed = new MockTransferFromAlwaysFailed(owner);
        mockDsce = new DSCEngine(tokenAddresses, priceFeedAddresses, address(mockTransferFromFailed));
        mockTransferFromFailed.transferOwnership(address(mockDsce));
        vm.stopPrank();

        vm.startPrank(user);
        ERC20Mock(weth).approve(address(mockDsce), AMOUNT_COLLATERAL);
        mockDsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        mockDsce.mintDsc(AMOUNT_MINT);
        vm.stopPrank();
        _;
    }

    function setUp() public {
        deployer = new DeployDSC();
        (dsc, dsce, helperConfig) = deployer.run();
        (ethUsdPriceFeed, btcUsdPriceFeed, weth, wbtc,) = helperConfig.activeNetworkConfig();
        ERC20Mock(weth).mint(user, STARTING_ERC20_BALANCE);
    }

    /*//////////////////////////////////////////////////////////////
                  depositCollateralAndMintDsc Tests
    //////////////////////////////////////////////////////////////*/
    function testDepositCollateralAndMintDsc() public {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateralAndMintDsc(weth, AMOUNT_COLLATERAL, AMOUNT_MINT);
        vm.stopPrank();
        uint256 expectedCollateralValue = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        (uint256 actualDscMinted, uint256 actualCollateralValueInUsd) = dsce.getAccountInformation(user);

        vm.assertEq(expectedCollateralValue, actualCollateralValueInUsd);
        vm.assertEq(AMOUNT_MINT, actualDscMinted);
    }

    function testRevertsIfMintedDscBreaksHealthFactor() public {
        uint256 overLimitMintAmount = AMOUNT_MINT * 2;
        uint256 expectedCollateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        uint256 expectedHealthFactor = dsce.calculateHealthFactor(overLimitMintAmount, expectedCollateralValueInUsd);
        //        console.log(expectedHealthFactor);
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));
        dsce.depositCollateralAndMintDsc(weth, AMOUNT_COLLATERAL, overLimitMintAmount);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                     redeemCollateralForDsc Tests
    //////////////////////////////////////////////////////////////*/
    function testRedeemCollateralForDsc() public depositedCollateral mintDsc {
        vm.startPrank(user);
        dsc.approve(address(dsce), AMOUNT_BURN);
        dsce.redeemCollateralForDsc(weth, AMOUNT_REDEEM, AMOUNT_BURN);
        vm.stopPrank();
        uint256 expectedDscBalance = AMOUNT_MINT - AMOUNT_BURN;
        uint256 expectedCollateralValue = dsce.getUsdValue(weth, AMOUNT_COLLATERAL - AMOUNT_REDEEM);
        (uint256 actualDscMinted, uint256 actualCollateralValueInUsd) = dsce.getAccountInformation(user);

        vm.assertEq(expectedDscBalance, actualDscMinted);
        vm.assertEq(expectedCollateralValue, actualCollateralValueInUsd);
    }

    function testMustRedeemMoreThanZero() public depositedCollateral mintDsc {
        vm.startPrank(user);
        dsc.approve(address(dsce), AMOUNT_BURN);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.redeemCollateralForDsc(weth, 0, AMOUNT_BURN);
        vm.stopPrank();
    }

    function testRevertsIfRedeemAmountMoreThanUserHas() public depositedCollateral {
        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__InsufficientCollateral.selector, AMOUNT_COLLATERAL, AMOUNT_REDEEM * 3
            )
        );
        dsce.redeemCollateral(weth, AMOUNT_REDEEM * 3);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                        depositCollateral Tests
    //////////////////////////////////////////////////////////////*/
    function testRevertsIfCollateralZero() public {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);

        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.depositCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRevertsWithUnapprovedCollateral() public {
        ERC20Mock ranToken = new ERC20Mock("Ran", "RAN", user, AMOUNT_COLLATERAL);
        vm.startPrank(user);
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__TokenNotAllowed.selector, address(ranToken)));
        dsce.depositCollateral(address(ranToken), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testCanEmitDepositCollateralEvent() public {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(dsce), AMOUNT_COLLATERAL);
        vm.expectEmit(true, true, true, false, address(dsce));
        emit DSCEngine.CollateralDeposited(user, weth, AMOUNT_COLLATERAL);
        dsce.depositCollateral(weth, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testCanDepositCollateralAndGetAccountInfo() public depositedCollateral {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = dsce.getAccountInformation(user);

        uint256 expectedTotalDscMinted = 0;
        uint256 expectedCollateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        uint256 expectedDepositAmount = dsce.getTokenAmountFromUsd(weth, collateralValueInUsd);

        vm.assertEq(totalDscMinted, expectedTotalDscMinted);
        vm.assertEq(collateralValueInUsd, expectedCollateralValueInUsd);
        vm.assertEq(AMOUNT_COLLATERAL, expectedDepositAmount);
    }

    function testCanDepositCollateralWithoutMintingDsc() public depositedCollateral {
        uint256 userBalance = dsc.balanceOf(user);
        vm.assertEq(userBalance, 0);
    }

    function testRevertsIfTransferFromFailed_DepositCollateral() public mockCollateralTokenAlwaysFailedSetup {
        vm.startPrank(user);
        ERC20Mock(address(mockTransferFromFailed)).approve(address(mockDsce), AMOUNT_COLLATERAL);
        vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);
        mockDsce.depositCollateral(address(mockTransferFromFailed), AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                            mintDsc Tests
    //////////////////////////////////////////////////////////////*/
    function testRevertsIfMintedDscBreaksHealthFactoe() public depositedCollateral {
        uint256 overLimitMintAmount = AMOUNT_MINT * 2;
        uint256 collateralValueInUsd = dsce.getAccountCollateralValue(user);
        uint256 collateralAdjustedForThreshold =
            collateralValueInUsd * dsce.getLiquidationThreshold() / dsce.getLiquidationPrecision();
        uint256 expectedHealthFactor = collateralAdjustedForThreshold * dsce.getPrecision() / overLimitMintAmount;
        vm.startPrank(user);
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));
        dsce.mintDsc(overLimitMintAmount);
        vm.stopPrank();
    }

    function testMintDsc() public depositedCollateral {
        vm.prank(user);
        dsce.mintDsc(AMOUNT_MINT);
        uint256 userBalance = dsc.balanceOf(user);
        vm.assertEq(userBalance, AMOUNT_MINT);
    }

    function testRvertsIfMintZeroDsc() public depositedCollateral {
        vm.startPrank(user);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.mintDsc(0);
        vm.stopPrank();
    }

    function testRevertsIfMintFailed() public mockDscMintAlwaysFailedSetup {
        vm.startPrank(user);
        vm.expectRevert(DSCEngine.DSCEngine__MintFailed.selector);
        mockDsce.mintDsc(AMOUNT_MINT);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                        redeemCollateral Tests
    //////////////////////////////////////////////////////////////*/
    function testRevertsIfRedeemCollateralBreaksHealthFactor() public depositedCollateral mintDsc {
        uint256 collateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL - AMOUNT_REDEEM);
        uint256 collateralAdjustedForThreshold =
            collateralValueInUsd * dsce.getLiquidationThreshold() / dsce.getLiquidationPrecision();
        uint256 expectedHealthFactor = collateralAdjustedForThreshold * dsce.getPrecision() / AMOUNT_MINT;
        vm.startPrank(user);
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));

        dsce.redeemCollateral(weth, AMOUNT_REDEEM);
        vm.stopPrank();
    }

    function testRevertsIfTransferFails_RedeemCollateral() public mockCollateralTokenAlwaysFailedSetup {
        vm.startPrank(user);
        ERC20Mock(address(mockTransferFailed)).approve(address(mockDsce), AMOUNT_COLLATERAL);
        mockDsce.depositCollateral(address(mockTransferFailed), AMOUNT_COLLATERAL);

        vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);
        mockDsce.redeemCollateral(address(mockTransferFailed), AMOUNT_REDEEM);
        vm.stopPrank();
    }

    function testRevertsIfRedeemAmountIsZero() public depositedCollateral mintDsc {
        vm.startPrank(user);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.redeemCollateral(weth, 0);
        vm.stopPrank();
    }

    function testRedeemCollateral() public depositedCollateral {
        uint256 exceptedCollateralAmount = AMOUNT_COLLATERAL - AMOUNT_REDEEM;
        vm.prank(user);
        dsce.redeemCollateral(weth, AMOUNT_REDEEM);
        uint256 actualCollateralAmount = dsce.getCollateralBalanceOfUser(user, weth);
        vm.assertEq(exceptedCollateralAmount, actualCollateralAmount);
    }

    function testEmitCollateralRedeemedWithCorrectArgs() public depositedCollateral {
        vm.startPrank(user);
        vm.expectEmit(true, true, true, true, address(dsce));
        emit DSCEngine.CollateralRedeem(user, user, weth, AMOUNT_REDEEM);
        dsce.redeemCollateral(weth, AMOUNT_REDEEM);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                            burnDsc Tests
    //////////////////////////////////////////////////////////////*/
    function testBurnDsc() public depositedCollateral mintDsc {
        uint256 expectedDscBalance = AMOUNT_MINT - AMOUNT_BURN;

        vm.startPrank(user);
        dsc.approve(address(dsce), AMOUNT_BURN);
        dsce.burnDsc(AMOUNT_BURN);
        uint256 actualDscBalance = dsc.balanceOf(user);
        vm.stopPrank();

        vm.assertEq(expectedDscBalance, actualDscBalance);
    }

    function testRevertsIfBurnMoreThanUserBalance() public depositedCollateral mintDsc {
        uint256 overLimitBurnAmount = AMOUNT_BURN * 3;
        uint256 mintedDsc = dsce.getDscMintedByUser(user);
        vm.startPrank(user);
        dsc.approve(address(dsce), overLimitBurnAmount);
        vm.expectRevert(
            abi.encodeWithSelector(
                DSCEngine.DSCEngine__BurnAmountExceedsMinted.selector, mintedDsc, overLimitBurnAmount
            )
        );
        dsce.burnDsc(overLimitBurnAmount);
        vm.stopPrank();
    }

    function testRevertsIfBurnZeroDsc() public depositedCollateral {
        vm.startPrank(user);
        vm.expectRevert(DSCEngine.DSCEngine__NeedsMoreThanZero.selector);
        dsce.burnDsc(0);
        vm.stopPrank();
    }

    function testRevertsIfTransferFromFailed_BurnDsc() public mockDscTransferFromAlwaysFailedSetup {
        vm.startPrank(user);
        ERC20Mock(weth).approve(address(mockTransferFromFailed), AMOUNT_BURN);
        vm.expectRevert(DSCEngine.DSCEngine__TransferFailed.selector);
        mockDsce.burnDsc(AMOUNT_BURN);
        vm.stopPrank();
    }

    /*//////////////////////////////////////////////////////////////
                            liquidate Tests
    //////////////////////////////////////////////////////////////*/
    function testRevertsIfUserHealthFactorIsOk() public depositedCollateral mintDsc {
        vm.startPrank(user);
        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorOk.selector);
        dsce.liquidate(weth, user, AMOUNT_COLLATERAL);
        vm.stopPrank();
    }

    function testRevertsIfLiquidatedUserHealthFactorNotImproved()
        public
        depositedCollateral
        mintDsc
        liquidatedUserSetUp
    {
        uint256 lessAmountLiquidate = AMOUNT_LIQUIDATE / 10;
        vm.startPrank(user);
        dsc.approve(address(dsce), lessAmountLiquidate);
        vm.expectRevert(DSCEngine.DSCEngine__HealthFactorNotImproved.selector);
        dsce.liquidate(weth, liquidatedUser, lessAmountLiquidate);
        vm.stopPrank();
    }

    function testRevertsIfLiquidatorHealthFactorBroken() public depositedCollateral mintDsc liquidatedUserSetUp {
        // 并非因为清算导致健康因子破产，而是 ethUsdPriceFeed 贬值了
        uint256 expectedHealthFactor = dsce.getHealthFactor(user);
        vm.startPrank(user);
        dsc.approve(address(dsce), AMOUNT_LIQUIDATE);
        vm.expectRevert(abi.encodeWithSelector(DSCEngine.DSCEngine__BreaksHealthFactor.selector, expectedHealthFactor));
        dsce.liquidate(weth, liquidatedUser, AMOUNT_LIQUIDATE);
        vm.stopPrank();
    }

    function testLiquidated() public depositedCollateral mintDsc liquidatedUserSetUp {
        // LiquidatedUser
        uint256 expectedLiquidatedUserDscMinted = AMOUNT_MINT - AMOUNT_LIQUIDATE;
        uint256 tokenAmountFromDebtCovered = dsce.getTokenAmountFromUsd(weth, AMOUNT_LIQUIDATE);
        uint256 bounsAmount = tokenAmountFromDebtCovered * dsce.getLiquidationBonus() / dsce.getLiquidationPrecision(); // 10% bonus
        uint256 totalCollateralToRedeem = tokenAmountFromDebtCovered + bounsAmount;
        uint256 expectedLiquidatedUserCollateralAmount = AMOUNT_COLLATERAL - totalCollateralToRedeem;

        uint256 collateralValueInUsd = dsce.getUsdValue(weth, expectedLiquidatedUserCollateralAmount);
        uint256 expectedLiquidatedUserHealthFactor =
            dsce.calculateHealthFactor(expectedLiquidatedUserDscMinted, collateralValueInUsd);
        // Liquidator
        uint256 expectedLiquidatorCollateralAmount = ERC20Mock(weth).balanceOf(user) + totalCollateralToRedeem;
        uint256 expectedLiquidatorDscAmount = dsc.balanceOf(user) - AMOUNT_LIQUIDATE;

        vm.startPrank(user);
        // 虽然清算本身不会降低 liquidator 的健康因子，但是 weth $2000->$1800，会导致健康因子破产
        // 因此需要需要额外在抵押一些东西，保持健康因子
        ERC20Mock(wbtc).mint(user, STARTING_ERC20_BALANCE);
        ERC20Mock(wbtc).approve(address(dsce), AMOUNT_COLLATERAL);
        dsce.depositCollateral(wbtc, AMOUNT_COLLATERAL);
        dsc.approve(address(dsce), AMOUNT_LIQUIDATE);
        dsce.liquidate(weth, liquidatedUser, AMOUNT_LIQUIDATE);
        vm.stopPrank();

        // LiquidatedUser
        uint256 actualLiquidatedUserDscMinted = dsce.getDscMintedByUser(liquidatedUser);
        uint256 actualLiquidatedUserCollateralAmount = dsce.getCollateralBalanceOfUser(liquidatedUser, weth);
        uint256 actualLiquidatedUserHealthFactor = dsce.getHealthFactor(liquidatedUser);

        vm.assertEq(expectedLiquidatedUserDscMinted, actualLiquidatedUserDscMinted);
        vm.assertEq(expectedLiquidatedUserCollateralAmount, actualLiquidatedUserCollateralAmount);
        vm.assertEq(expectedLiquidatedUserHealthFactor, actualLiquidatedUserHealthFactor);

        // Liquidator
        uint256 actualLiquidatorCollateralAmount = ERC20Mock(weth).balanceOf(user);
        uint256 actualLiquidatorDscAmount = dsc.balanceOf(user);

        vm.assertEq(expectedLiquidatorCollateralAmount, actualLiquidatorCollateralAmount);
        vm.assertEq(expectedLiquidatorDscAmount, actualLiquidatorDscAmount);
    }

    /*//////////////////////////////////////////////////////////////
                     calculateHealthFactor Tests
    //////////////////////////////////////////////////////////////*/
    function testCalculateHealthFactor() public depositedCollateral mintDsc {
        uint256 collateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        uint256 collateralAdjustedForThreshold =
            collateralValueInUsd * dsce.getLiquidationThreshold() / dsce.getLiquidationPrecision();
        uint256 expectedHealthFactor = collateralAdjustedForThreshold * dsce.getPrecision() / AMOUNT_MINT;
        uint256 actualHealthFactor = dsce.calculateHealthFactor(AMOUNT_MINT, collateralValueInUsd);

        vm.assertEq(expectedHealthFactor, actualHealthFactor);
    }

    function testIfCalculateHealthFactorWorksWithZeroDsc() public depositedCollateral {
        uint256 collateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        uint256 expectedHealthFactor = type(uint256).max;
        uint256 actualHealthFactor = dsce.calculateHealthFactor(0, collateralValueInUsd);
        vm.assertEq(expectedHealthFactor, actualHealthFactor);
    }

    /*//////////////////////////////////////////////////////////////
                          Constructor Tests
    //////////////////////////////////////////////////////////////*/

    function testRevertsIfTokenLengthDoesntMatchPriceFeeds() public {
        tokenAddresses.push(weth);
        priceFeedAddresses.push(ethUsdPriceFeed);
        priceFeedAddresses.push(btcUsdPriceFeed);

        vm.expectRevert(DSCEngine.DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeSameLength.selector);
        new DSCEngine(tokenAddresses, priceFeedAddresses, address(dsc));
    }

    /*//////////////////////////////////////////////////////////////
                          Get Function Tests
    //////////////////////////////////////////////////////////////*/
    function testGetUsdValue() public view {
        uint256 ethAmount = 15e18;
        uint256 expectedUsd = 30000e18;
        uint256 actualUsd = dsce.getUsdValue(weth, ethAmount);
        assertEq(expectedUsd, actualUsd);
    }

    function testGetAccountCollateralValue() public depositedCollateral {
        uint256 expectedCollateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL); // Mock weth price is $2000
        uint256 actualCollateralValueInUsd = dsce.getAccountCollateralValue(user);
        vm.assertEq(expectedCollateralValueInUsd, actualCollateralValueInUsd);
    }

    function testGetTokenAmountFromUsd() public view {
        uint256 usdAmountInWei = 100e18;
        uint256 expectedWeth = 0.05 ether; // Assuming ETH price is $2000
        uint256 actualWeth = dsce.getTokenAmountFromUsd(weth, usdAmountInWei);
        assertEq(expectedWeth, actualWeth);
    }

    function testGetAccountInformation() public depositedCollateral mintDsc {
        (uint256 actualDscMinted, uint256 actualCollateralValueInUsd) = dsce.getAccountInformation(user);
        uint256 expectedCollateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        vm.assertEq(AMOUNT_MINT, actualDscMinted);
        vm.assertEq(expectedCollateralValueInUsd, actualCollateralValueInUsd);
    }

    function testGetHealthFactor() public depositedCollateral mintDsc {
        uint256 collateralValueInUsd = dsce.getUsdValue(weth, AMOUNT_COLLATERAL);
        uint256 collateralAdjustedForThreshold =
            collateralValueInUsd * dsce.getLiquidationThreshold() / dsce.getLiquidationPrecision();
        uint256 expectedHealthFactor = collateralAdjustedForThreshold * dsce.getPrecision() / AMOUNT_MINT;
        uint256 actualHealthFactor = dsce.getHealthFactor(user);

        vm.assertEq(expectedHealthFactor, actualHealthFactor);
    }

    function testHealthFactorCanGoBelowOne() public depositedCollateral mintDsc {
        int256 newPrice = 1800e8;
        uint256 collateralValueInUsd =
            uint256(newPrice) * dsce.getAdditionalFeedPrecision() * AMOUNT_COLLATERAL / dsce.getPrecision();
        uint256 collateralAdjustedForThreshold =
            collateralValueInUsd * dsce.getLiquidationThreshold() / dsce.getLiquidationPrecision();
        uint256 expectedHealthFactor = collateralAdjustedForThreshold * dsce.getPrecision() / AMOUNT_MINT;
        MockV3Aggregator(ethUsdPriceFeed).updateAnswer(newPrice);
        uint256 acturalHealthFactor = dsce.getHealthFactor(user);
        assertEq(expectedHealthFactor, acturalHealthFactor);
        assertLt(acturalHealthFactor, dsce.getMinHealthFactor());
    }

    function testGetDsc() public view {
        address dscAddress = dsce.getDsc();
        vm.assertEq(dscAddress, address(dsc));
    }

    function testGetCollateralTokenPriceFeed() public view {
        address priceFeed = dsce.getCollateralTokenPriceFeed(weth);
        vm.assertEq(priceFeed, ethUsdPriceFeed);
    }

    function testGetCollateralBalanceOfUser() public depositedCollateral {
        uint256 expectedBalance = AMOUNT_COLLATERAL;
        uint256 actualBalance = dsce.getCollateralBalanceOfUser(user, weth);
        vm.assertEq(expectedBalance, actualBalance);
    }

    function testGetDscMintedByUser() public depositedCollateral mintDsc {
        uint256 expectedDscMinted = AMOUNT_MINT;
        uint256 actualDscMinted = dsce.getDscMintedByUser(user);
        vm.assertEq(expectedDscMinted, actualDscMinted);
    }

    function testGetCollateralTokens() public view {
        address[] memory collateralTokens = dsce.getCollateralTokens();
        vm.assertEq(collateralTokens[0], weth);
        vm.assertEq(collateralTokens[1], wbtc);
    }

    function testGetAdditionalFeedPrecision() public view {
        uint256 feedPrecision = dsce.getAdditionalFeedPrecision();
        vm.assertEq(feedPrecision, 1e10);
    }

    function testGetPrecision() public view {
        uint256 precision = dsce.getPrecision();
        vm.assertEq(precision, 1e18);
    }

    function testGetLiquidationThreshold() public view {
        uint256 liquidationThreshold = dsce.getLiquidationThreshold();
        vm.assertEq(liquidationThreshold, 50);
    }

    function testGetLiquidationPrecision() public view {
        uint256 liquidationPrecision = dsce.getLiquidationPrecision();
        vm.assertEq(liquidationPrecision, 100);
    }

    function testGetLiquidationBonus() public view {
        uint256 liquidationBonus = dsce.getLiquidationBonus();
        vm.assertEq(liquidationBonus, 10);
    }

    function testGetMinHealthFactor() public view {
        uint256 minHealthFactor = dsce.getMinHealthFactor();
        vm.assertEq(minHealthFactor, 1e18);
    }
}
