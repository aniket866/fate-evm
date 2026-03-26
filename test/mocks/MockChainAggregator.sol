// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.19;

/**
 * @title MockChainlinkAggregator
 * @dev Mock implementation of Chainlink's AggregatorV3Interface for testing
 */
contract MockChainlinkAggregator {
    uint8 public decimals;
    string public description;
    uint256 public version = 1;

    int256 private _latestAnswer;
    uint256 private _latestTimestamp;
    uint80 private _latestRoundId;

    mapping(uint80 => int256) private _answers;
    mapping(uint80 => uint256) private _timestamps;
    mapping(uint80 => uint80) private _answeredInRound;

    event AnswerUpdated(int256 indexed current, uint256 indexed roundId, uint256 updatedAt);
    event NewRound(uint256 indexed roundId, address indexed startedBy, uint256 startedAt);

    constructor(uint8 _decimals, string memory _description) {
        decimals = _decimals;
        description = _description;
        _latestRoundId = 1;
        _latestTimestamp = block.timestamp;
        _latestAnswer = 0; // Initialize with a non-zero value to prevent issues
    }

    function updateAnswer(int256 _answer) external {
        _latestRoundId++;
        _latestAnswer = _answer;
        _latestTimestamp = block.timestamp;

        _answers[_latestRoundId] = _answer;
        _timestamps[_latestRoundId] = _latestTimestamp;
        _answeredInRound[_latestRoundId] = _latestRoundId;

        emit AnswerUpdated(_answer, _latestRoundId, _latestTimestamp);
        emit NewRound(_latestRoundId, msg.sender, _latestTimestamp);
    }

    function setUpdatedAt(uint256 _timestamp) external {
        _latestTimestamp = _timestamp;
        _timestamps[_latestRoundId] = _timestamp;
    }

    function latestRoundData()
        external
        view
        returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)
    {
        return (
            _latestRoundId,
            _latestAnswer,
            _latestTimestamp, // startedAt
            _latestTimestamp, // updatedAt
            _latestRoundId // answeredInRound
        );
    }

    function getRoundData(uint80 _roundId)
        external
        view
        returns (uint80 roundId, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound)
    {
        return (_roundId, _answers[_roundId], _timestamps[_roundId], _timestamps[_roundId], _answeredInRound[_roundId]);
    }

    function latestAnswer() external view returns (int256) {
        return _latestAnswer;
    }

    function latestTimestamp() external view returns (uint256) {
        return _latestTimestamp;
    }

    function latestRound() external view returns (uint256) {
        return _latestRoundId;
    }

    function getAnswer(uint256 roundId) external view returns (int256) {
        return _answers[uint80(roundId)];
    }

    function getTimestamp(uint256 roundId) external view returns (uint256) {
        return _timestamps[uint80(roundId)];
    }
}
