// SPDX-License-Identifier: MIT
pragma solidity 0.8.28;

import {Test} from "forge-std/Test.sol";
import {OracleLib} from "../../src/libraries/OracleLib.sol";
import {MockV3Aggregator} from "@chainlink/contracts/src/v0.8/tests/MockV3Aggregator.sol";

contract OracleLibTest is Test {
    MockV3Aggregator private priceFeed;

    uint256 private constant TIMEOUT = 3 hours;

    using OracleLib for MockV3Aggregator;

    function setUp() public {
        priceFeed = new MockV3Aggregator(8, 2000e8);
    }

    function test_StaleCheckLatestRoundData_Success() public {
        // 设置最新的价格数据，时间戳为当前时间
        uint80 roundId = 1;
        int256 answer = 2000 * 10 ** 8; // $2000
        uint256 updatedAt = block.timestamp;
        uint80 answeredInRound = 1;

        priceFeed.updateRoundData(roundId, answer, updatedAt, answeredInRound);

        // 调用库函数
        (
            uint80 returnedRoundId,
            int256 returnedAnswer,
            /*uint256 returnedStartedAt*/
            ,
            uint256 returnedUpdatedAt,
            uint80 returnedAnsweredInRound
        ) = priceFeed.staleCheckLatestRoundData();

        // 验证返回数据正确
        assertEq(returnedRoundId, roundId);
        assertEq(returnedAnswer, answer);
        assertEq(returnedUpdatedAt, updatedAt);
        assertEq(returnedAnsweredInRound, answeredInRound);
    }

    function test_StaleCheckLatestRoundData_RevertWhen_StalePrice() public {
        // 设置过期的价格数据（超过3小时）
        vm.warp(block.timestamp + 1 days);
        uint256 staleUpdatedAt = block.timestamp - TIMEOUT - 1;
        priceFeed.updateRoundData(1, 2000 * 10 ** 8, staleUpdatedAt, 1);

        // 应该回退
        vm.expectRevert(OracleLib.OracleLib_StalePrice.selector);
        priceFeed.staleCheckLatestRoundData();
    }
}
