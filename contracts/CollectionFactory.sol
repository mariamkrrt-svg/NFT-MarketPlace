// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Collection} from "./Collection.sol";

contract CollectionFactory {
    event CollectionCreated(
        address indexed collection,
        address indexed creator,
        string name,
        string symbol,
        uint96 royaltyBps
    );

    /// @notice Deploys a collection with the caller as its owner and royalty recipient.
    function createCollection(
        string calldata name,
        string calldata symbol,
        uint96 royaltyBps
    ) external returns (address collection) {
        collection = address(new Collection(name, symbol, msg.sender, royaltyBps));
        emit CollectionCreated(collection, msg.sender, name, symbol, royaltyBps);
    }
}
