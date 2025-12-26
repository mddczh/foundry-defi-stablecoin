// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {AggregatorV3Interface} from "@chainlink/contracts/src/v0.8/shared/interfaces/AggregatorV3Interface.sol";

/**
 * @title OracleLib
 * @author
 * @notice 本库用于检测 Chainlink 预言机是否返回了过时的数据。
 * 如果价格过期，函数将回退，使 DSCEngine 无法使用 —— 这是我们有意为之。
 * 我们希望：一旦价格过时，协议就冻结。
 *
 * 所以，如果 Chainlink 网络崩了，而你又在协议中锁了很多钱……那也没办法 😅。
 */
library OracleLib {
    error OracleLib_StalePrice();

    uint256 private constant TIMEOUT = 3 hours;

    function staleCheckLatestRoundData(AggregatorV3Interface priceFeed)
        public
        view
        returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)
    {
        (roundId, answer, startedAt, updatedAt, answeredInRound) = priceFeed.latestRoundData();
        uint256 secondSince = block.timestamp - updatedAt;
        if (secondSince > TIMEOUT) revert OracleLib_StalePrice();
    }
}
