// SPDX-License-Identifier: MIT

// 本合约为：外部、去中心化、锚定美元、基于加密资产抵押的低波动代币

// 合约结构：
// version 版本声明
// imports 导入依赖
// interfaces, libraries, contracts 接口、库、合约
// errors 自定义错误
// Type declarations 类型声明
// State variables 状态变量
// Events 事件
// Modifiers 修饰符
// Functions 函数定义

// 函数顺序：
// constructor 构造函数
// receive 函数（如果有）
// fallback 函数（如果有）
// external 外部函数
// public 公共函数
// internal 内部函数
// private 私有函数
// view/pure 查询函数

pragma solidity 0.8.28;

import {ERC20Burnable, ERC20} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title DecentralizedStableCoin
 * @author
 * Collateral: Exogenous (ETH & BTC)
 * Minting: Algorithmic
 * Relative Stability: Pegged to USD
 *
 * 本合约受 DSCEngine 管控，仅用于实现稳定币的 ERC20 标准接口。
 */
contract DecentralizedStableCoin is ERC20Burnable, Ownable {
    error DecentralizedStableCoin__MustBeMoreThanZero();
    error DecentralizedStableCoin__BurnAmountExceedsBalance();
    error DecentralizedStableCoin__NotZeroAddress();

    constructor(address initialOwner) ERC20("DecentralizedStableCoin", "DSC") Ownable(initialOwner) {}

    // @follow-up 笔记上是 external
    function burn(uint256 _amount) public override onlyOwner {
        uint256 balance = balanceOf(msg.sender);
        if (_amount <= 0) revert DecentralizedStableCoin__MustBeMoreThanZero();
        if (_amount > balance) revert DecentralizedStableCoin__BurnAmountExceedsBalance();
        super.burn(_amount);
    }

    function mint(address _to, uint256 _amount) external onlyOwner returns (bool) {
        if (_to == address(0)) revert DecentralizedStableCoin__NotZeroAddress();
        if (_amount <= 0) revert DecentralizedStableCoin__MustBeMoreThanZero();
        _mint(_to, _amount);
        return true;
    }
}
