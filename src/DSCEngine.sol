// SPDX-License-Identifier: MIT

// 这是一个外源（Exogenous）、去中心化（Decentralized）、锚定美元（Anchored）的加密资产抵押、低波动的稳定币系统

// 合约结构布局：
// 版本号
// 引入依赖
// 接口、库、合约
// 错误定义
// 类型声明
// 状态变量
// 事件定义
// 修饰器
// 函数定义

// 函数布局：
// 构造函数
// receive（如果存在）
// fallback（如果存在）
// external
// public
// internal
// private
// view / pure 函数

// Layout of Contract:
// version
// imports
// interfaces, libraries, contracts
// errors
// Type declarations
// State variables
// Events
// Modifiers
// Functions

// Layout of Functions:
// constructor
// receive function (if exists)
// fallback function (if exists)
// external
// public
// internal
// private
// view & pure functions

pragma solidity 0.8.28;

import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";
import {DecentralizedStableCoin} from "./DecentralizedStableCoin.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {OracleLib} from "./libraries/OracleLib.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title
 * @author
 * 本系统设计目标是尽可能精简，同时始终保持 1 枚代币 ≈ $1 的锚定稳定性。
 *
 * 本稳定币具有以下属性：
 * - 外源资产抵押（Exogenously Collateralized）
 * - 锚定美元（Dollar Pegged）
 * - 算法稳定机制（Algorithmically Stable）
 *
 * 该系统类似于 DAI —— 但没有治理机制、没有费用、仅由 WETH 和 WBTC 支持。
 *
 * ⚠️ 我们的 DSC 系统必须始终保持“超额抵押”状态。
 * 抵押资产总值 < DSC 总面值 的情况绝不应发生。
 *
 * @notice 此合约是整个去中心化稳定币系统的核心，负责处理 DSC 的铸造、销毁、抵押与提取等逻辑。
 * @notice 合约设计灵感来源于 MakerDAO 的 DSS 系统。
 * @notice
 */
contract DSCEngine is ReentrancyGuard {
    /*//////////////////////////////////////////////////////////////
                                Errors                            
    //////////////////////////////////////////////////////////////*/

    error DSCEngine__NeedsMoreThanZero();
    error DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeSameLength();
    error DSCEngine__TokenNotAllowed(address token);
    error DSCEngine__TransferFailed();
    error DSCEngine__BreaksHealthFactor(uint256);
    error DSCEngine__MintFailed();
    error DSCEngine__HealthFactorOk();
    error DSCEngine__HealthFactorNotImproved();
    error DSCEngine__BurnAmountExceedsMinted(uint256 minted, uint256 burnAmount);
    error DSCEngine__InsufficientCollateral(uint256 available, uint256 requested);

    /*//////////////////////////////////////////////////////////////
                          Type Declarations
    //////////////////////////////////////////////////////////////*/

    using OracleLib for AggregatorV3Interface;

    /*//////////////////////////////////////////////////////////////
                             State Variables                           
    //////////////////////////////////////////////////////////////*/

    DecentralizedStableCoin private immutable I_DSC;
    mapping(address token => address priceFeed) private _priceFeeds;
    mapping(address user => mapping(address token => uint256 amount)) private _collateralDeposited;
    mapping(address user => uint256 amountDscMinted) private _dscMinted;
    address[] private _collateralTokens;

    uint256 private constant ADDITIONAL_FEED_PRECISION = 1e10;
    uint256 private constant PRECISION = 1e18;
    uint256 private constant LIQUIDATION_THRESHOLD = 50;
    uint256 private constant LIQUIDATION_PRECISION = 100;
    uint256 private constant LIQUIDATION_BONUS = 10; // 10% 清算奖励
    uint256 private constant MIN_HEALTH_FACTOR = 1e18;

    /*//////////////////////////////////////////////////////////////
                                Events                            
    //////////////////////////////////////////////////////////////*/

    event CollateralDeposited(address indexed user, address indexed token, uint256 indexed amount);
    event CollateralRedeem(address indexed redeemFrom, address indexed redeemTo, address indexed token, uint256 amount);

    /*//////////////////////////////////////////////////////////////
                                Modifiers                          
    //////////////////////////////////////////////////////////////*/

    modifier moreThanZero(uint256 amount) {
        _checkZero(amount);
        _;
    }

    modifier isAllowedToken(address token) {
        _checkToken(token);
        _;
    }

    /*//////////////////////////////////////////////////////////////
                                Function                          
    //////////////////////////////////////////////////////////////*/

    constructor(address[] memory tokenAddresses, address[] memory priceFeedAddresses, address dscAddress) {
        if (tokenAddresses.length != priceFeedAddresses.length) {
            revert DSCEngine__TokenAddressesAndPriceFeedAddressesMustBeSameLength();
        }

        for (uint256 i = 0; i < tokenAddresses.length; i++) {
            _priceFeeds[tokenAddresses[i]] = priceFeedAddresses[i];
            _collateralTokens.push(tokenAddresses[i]);
        }

        I_DSC = DecentralizedStableCoin(dscAddress);
    }

    /*//////////////////////////////////////////////////////////////
                      External & Public Function
    //////////////////////////////////////////////////////////////*/

    /**
     * 抵押并铸造 DSC
     * @param tokenCollateralAddress: 要抵押的 ERC20 代币地址
     * @param amountCollateral: 抵押的代币数量
     * @param amountDscToMint: 计划铸造的稳定币 DSC 数量
     * @notice 该函数会在一次交易中完成抵押和铸币两个操作
     */
    function depositCollateralAndMintDsc(
        address tokenCollateralAddress,
        uint256 amountCollateral,
        uint256 amountDscToMint
    ) external {
        depositCollateral(tokenCollateralAddress, amountCollateral);
        mintDsc(amountDscToMint);
    }

    /**
     * 赎回抵押品并销毁 DSC
     * @param tokenCollateralAddress: 要赎回的抵押品地址
     * @param amountCollateral: 要赎回的抵押品数量
     * @param amountDscToBurn: 要销毁的 DSC 数量
     * @notice 本函数会在一笔交易中销毁 DSC 并赎回对应的抵押品
     */
    function redeemCollateralForDsc(address tokenCollateralAddress, uint256 amountCollateral, uint256 amountDscToBurn)
        external
    {
        burnDsc(amountDscToBurn);
        redeemCollateral(tokenCollateralAddress, amountCollateral);
    }

    /**
     * @param collateral: 用于清算的 ERC20 抵押品地址，将从抵押不足的用户那里取走
     * @param user: 被清算的用户，其健康因子需低于 MIN_HEALTH_FACTOR
     * @param debtToCover: 清算者愿意承担的 DSC 债务（美元），部分清算也是允许的
     * @notice 允许健康因子 = MIN_HEALTH_FACTOR
     * @notice 清算会降低被清算人 totalDscMinted 和 collateralAmount，但不会影响清算人的这两个值，即不会影响清算人的健康因子
     * - 你会获得约 10% 的清算奖励（LIQUIDATION_BONUS）
     * - 假设协议整体约 150% 抵押率，该机制才会正常运作
     * - 若系统整体仅有 100% 抵押率，可能无法激励任何人进行清算（例如价格暴跌之前还没及时清算）
     */
    function liquidate(address collateral, address user, uint256 debtToCover)
        external
        moreThanZero(debtToCover)
        nonReentrant
        isAllowedToken(collateral)
    {
        // 检查 user 的健康因子
        uint256 startingUserHealthFactor = _healthFactor(user);
        //        console.log("startingUserHealthFactor: ", startingUserHealthFactor);
        if (startingUserHealthFactor >= MIN_HEALTH_FACTOR) revert DSCEngine__HealthFactorOk();
        // 销毁他们的 dsc 并获取他们的抵押品
        // 1 ether = $2000
        // 0.05 ether = $100 ether -> $50 dsc
        // 1 ether = $1500
        // 0.05 ether = $75 ether -> $37.5dsc = 150% < 200%
        // $50 dsc -> 0.03333 ether * 1.1 = 0.03667 ether
        // 0.03667 ether ≈ $55
        // $55 - $50 = $5 -> 10% 清算奖励
        uint256 tokenAmountFromDebtCovered = getTokenAmountFromUsd(collateral, debtToCover);
        //        console.log("tokenAmountFromDebtCovered: ", tokenAmountFromDebtCovered);
        uint256 bonusAmount = (tokenAmountFromDebtCovered * LIQUIDATION_BONUS) / LIQUIDATION_PRECISION;
        uint256 totalCollateralToRedeem = tokenAmountFromDebtCovered + bonusAmount;

        _redeemCollateral(collateral, totalCollateralToRedeem, user, msg.sender);
        _burnDsc(debtToCover, user, msg.sender);

        uint256 endingUserHealthFactor = _healthFactor(user);
        //        console.log("endingUserHealthFactor: ", endingUserHealthFactor);
        if (endingUserHealthFactor < MIN_HEALTH_FACTOR) {
            // 如果清算后用户的健康因子仍然低于 MIN_HEALTH_FACTOR，则抛出异常
            revert DSCEngine__HealthFactorNotImproved();
        }

        _revertIfHealthFactorIsBroken(msg.sender);
    }

    /**
     * 抵押
     * @param tokenCollateralAddress 所抵押 ERC20 资产的地址
     * @param amountCollateral 抵押的金额
     * @notice 需要先授权 ERC20 代币给 DSCEngine 合约， approve 函数
     */
    function depositCollateral(address tokenCollateralAddress, uint256 amountCollateral)
        public
        moreThanZero(amountCollateral)
        isAllowedToken(tokenCollateralAddress)
        nonReentrant
    {
        _collateralDeposited[msg.sender][tokenCollateralAddress] += amountCollateral;
        emit CollateralDeposited(msg.sender, tokenCollateralAddress, amountCollateral);

        bool success = IERC20(tokenCollateralAddress).transferFrom(msg.sender, address(this), amountCollateral);
        if (!success) revert DSCEngine__TransferFailed();
    }

    /**
     * 赎回
     * @param tokenCollateralAddress 抵押的 ERC20 代币地址
     * @param amountCollateral 要赎回的金额
     * @notice 赎回抵押的金额，但不能破坏健康因子
     */
    function redeemCollateral(address tokenCollateralAddress, uint256 amountCollateral)
        public
        moreThanZero(amountCollateral)
        nonReentrant
        isAllowedToken(tokenCollateralAddress)
    {
        _redeemCollateral(tokenCollateralAddress, amountCollateral, msg.sender, msg.sender);

        _revertIfHealthFactorIsBroken(msg.sender);
    }

    /**
     * 铸造
     * @param amountDscToMint 需要铸造的 dsc 数量
     * @notice 抵押品充足时才能铸造
     */
    function mintDsc(uint256 amountDscToMint) public moreThanZero(amountDscToMint) nonReentrant {
        _dscMinted[msg.sender] += amountDscToMint;
        _revertIfHealthFactorIsBroken(msg.sender);
        bool minted = I_DSC.mint(msg.sender, amountDscToMint);
        if (!minted) revert DSCEngine__MintFailed();
    }

    /**
     * 销毁
     * @param amount 要销毁的金额
     * @notice 需要先授权 DSC 代币给 DSCEngine 合约， approve 函数
     * @notice 销毁 DSC 实际上是在减轻债务，只会提高健康因子
     */
    function burnDsc(uint256 amount) public moreThanZero(amount) {
        _burnDsc(amount, msg.sender, msg.sender);
        // todo 理论上不应触发，因为销毁 DSC 实际上是在减轻债务，只会提高健康因子。将来进行 gas 优化时，可能会删除这一检查。
        _revertIfHealthFactorIsBroken(msg.sender);
    }

    /*//////////////////////////////////////////////////////////////
                     Internal & Private Functions
    //////////////////////////////////////////////////////////////*/
    function _checkZero(uint256 amount) private pure {
        if (amount == 0) revert DSCEngine__NeedsMoreThanZero();
    }

    function _checkToken(address token) private view {
        if (_priceFeeds[token] == address(0)) revert DSCEngine__TokenNotAllowed(token);
    }

    /**
     * 赎回抵押品
     * @param tokenCollateralAddress 抵押的 ERC20 代币地址
     * @param amountCollateral 要赎回的金额
     * @param from 要赎回的抵押品先前的抵押人
     * @param to 赎回的接收人
     * @notice 此函数不会检查健康因子是否被破坏，调用者需要自行确保在调用前检查健康因子。
     * @notice 没有验证 s_collateralDeposited[from][tokenCollateralAddress] -= amountCollateral; 是否小于0 （已解决）
     */
    function _redeemCollateral(address tokenCollateralAddress, uint256 amountCollateral, address from, address to)
        private
    {
        uint256 available = _collateralDeposited[from][tokenCollateralAddress];
        if (available < amountCollateral) {
            revert DSCEngine__InsufficientCollateral(available, amountCollateral);
        }
        _collateralDeposited[from][tokenCollateralAddress] -= amountCollateral;
        emit CollateralRedeem(from, to, tokenCollateralAddress, amountCollateral);

        bool success = IERC20(tokenCollateralAddress).transfer(to, amountCollateral);
        if (!success) revert DSCEngine__TransferFailed();
    }

    /**
     * 销毁 DSC
     * @param amountDscToBurn 要销毁的 DSC 数量
     * @param onBehalfOf 要销毁的 DSC 先前的铸造人
     * @param dscFrom 要销毁的 DSC 来源人
     * @notice 此函数会减少 dscFrom 持有的 DSC 数量，同时减少 onBehalfOf 已铸造（债务）的 DSC。
     * @notice 需要先授权 DSC 代币给 DSCEngine 合约， approve 函数
     */
    function _burnDsc(uint256 amountDscToBurn, address onBehalfOf, address dscFrom) private {
        uint256 mintedAmount = _dscMinted[onBehalfOf];
        if (mintedAmount < amountDscToBurn) {
            revert DSCEngine__BurnAmountExceedsMinted(mintedAmount, amountDscToBurn);
        }
        _dscMinted[onBehalfOf] -= amountDscToBurn;

        bool success = I_DSC.transferFrom(dscFrom, address(this), amountDscToBurn);
        if (!success) revert DSCEngine__TransferFailed();

        I_DSC.burn(amountDscToBurn);
    }

    /*//////////////////////////////////////////////////////////////
                    External & Public View Functions
    //////////////////////////////////////////////////////////////*/

    function getAccountCollateralValue(address user) public view returns (uint256) {
        uint256 totalCollateralValueInUsd;
        for (uint256 i = 0; i < _collateralTokens.length; i++) {
            address token = _collateralTokens[i];
            uint256 amount = _collateralDeposited[user][token];
            totalCollateralValueInUsd += _getUsdValue(token, amount);
        }
        return totalCollateralValueInUsd;
    }

    function getTokenAmountFromUsd(address token, uint256 usdAmountInWei) public view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(_priceFeeds[token]);
        (, int256 price,,,) = priceFeed.staleCheckLatestRoundData();
        // 总金额 / 单价 = 数量
        return (usdAmountInWei * PRECISION) / (uint256(price) * ADDITIONAL_FEED_PRECISION);
    }

    function getUsdValue(address token, uint256 amount) external view returns (uint256) {
        return _getUsdValue(token, amount);
    }

    function getAccountInformation(address user)
        external
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUsd)
    {
        (totalDscMinted, collateralValueInUsd) = _getAccountInformation(user);
    }

    function getHealthFactor(address user) external view returns (uint256) {
        return _healthFactor(user);
    }

    function calculateHealthFactor(uint256 totalDscMinted, uint256 collateralValueInUsd)
        external
        pure
        returns (uint256)
    {
        return _calculateHealthFactor(totalDscMinted, collateralValueInUsd);
    }

    function getDsc() external view returns (address) {
        return address(I_DSC);
    }

    function getCollateralTokenPriceFeed(address token) external view returns (address) {
        return _priceFeeds[token];
    }

    function getCollateralBalanceOfUser(address user, address token) external view returns (uint256) {
        return _collateralDeposited[user][token];
    }

    function getDscMintedByUser(address user) external view returns (uint256) {
        return _dscMinted[user];
    }

    function getCollateralTokens() external view returns (address[] memory) {
        return _collateralTokens;
    }

    function getAdditionalFeedPrecision() external pure returns (uint256) {
        return ADDITIONAL_FEED_PRECISION;
    }

    function getPrecision() external pure returns (uint256) {
        return PRECISION;
    }

    function getLiquidationThreshold() external pure returns (uint256) {
        return LIQUIDATION_THRESHOLD;
    }

    function getLiquidationPrecision() external pure returns (uint256) {
        return LIQUIDATION_PRECISION;
    }

    function getLiquidationBonus() external pure returns (uint256) {
        return LIQUIDATION_BONUS;
    }

    function getMinHealthFactor() external pure returns (uint256) {
        return MIN_HEALTH_FACTOR;
    }

    /*//////////////////////////////////////////////////////////////
                    Internal & Private View Functions
    //////////////////////////////////////////////////////////////*/

    /**
     * 如果用户的健康因子低于 MIN_HEALTH_FACTOR，则抛出异常
     * @param user 用户地址
     */
    function _revertIfHealthFactorIsBroken(address user) internal view {
        uint256 userHealthFactor = _healthFactor(user);
        if (userHealthFactor < MIN_HEALTH_FACTOR) revert DSCEngine__BreaksHealthFactor(userHealthFactor);
    }

    /**
     * 返回用户接近清算的程度
     * 健康因子 = 抵押品价值（根据阈值调整后的） / DSC 债务（已铸造数量）
     * 如果健康因子 < 1，用户可能被清算
     * @param user 用户地址
     */
    function _healthFactor(address user) private view returns (uint256) {
        (uint256 totalDscMinted, uint256 collateralValueInUsd) = _getAccountInformation(user);

        return _calculateHealthFactor(totalDscMinted, collateralValueInUsd);
    }

    function _calculateHealthFactor(uint256 totalDscMinted, uint256 collateralValueInUsd)
        private
        pure
        returns (uint256)
    {
        if (totalDscMinted == 0) {
            // 如果没有铸造任何 DSC，则健康因子为无穷大
            return type(uint256).max;
        }
        uint256 collateralAdjustedForThreshold = (collateralValueInUsd * LIQUIDATION_THRESHOLD) / LIQUIDATION_PRECISION;
        uint256 healthFactor = (collateralAdjustedForThreshold * PRECISION) / totalDscMinted;

        return healthFactor;
    }

    function _getAccountInformation(address user)
        private
        view
        returns (uint256 totalDscMinted, uint256 collateralValueInUsd)
    {
        totalDscMinted = _dscMinted[user];
        collateralValueInUsd = getAccountCollateralValue(user);
    }

    function _getUsdValue(address token, uint256 amount) private view returns (uint256) {
        AggregatorV3Interface priceFeed = AggregatorV3Interface(_priceFeeds[token]);
        (, int256 price,,,) = priceFeed.staleCheckLatestRoundData();
        return uint256(price) * ADDITIONAL_FEED_PRECISION * amount / PRECISION;
    }
}
