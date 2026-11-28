// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IERC721Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {Collection} from "../contracts/Collection.sol";
import {CollectionFactory} from "../contracts/CollectionFactory.sol";
import {Marketplace} from "../contracts/Marketplace.sol";

interface Vm {
    struct Log {
        bytes32[] topics;
        bytes data;
        address emitter;
    }

    function deal(address account, uint256 balance) external;
    function prank(address sender) external;
    function expectRevert(bytes calldata revertData) external;
    function expectRevert(bytes4 selector) external;
    function expectEmit(bool topic1, bool topic2, bool topic3, bool data, address emitter) external;
    function recordLogs() external;
    function getRecordedLogs() external returns (Log[] memory);
}

abstract contract TestSetup {
    Vm internal constant vm = Vm(address(uint160(uint256(keccak256("hevm cheat code")))));
    address internal constant CREATOR = address(0xA11CE);
    uint96 internal constant ROYALTY_BPS = 500;
    string internal constant METADATA_URI = "ipfs://test-cid/card.json";
}

contract CollectionTest is TestSetup {
    CollectionFactory private factory;

    function setUp() public {
        factory = new CollectionFactory();
    }

    function testCreateCollection() public {
        vm.recordLogs();
        Collection collection = _createCollection();
        Vm.Log[] memory logs = vm.getRecordedLogs();

        require(collection.owner() == CREATOR, "Creator should own the collection");
        require(keccak256(bytes(collection.name())) == keccak256("Test Cards"), "Incorrect name");
        require(keccak256(bytes(collection.symbol())) == keccak256("CARD"), "Incorrect symbol");

        // OwnershipTransferred is emitted by the collection before the factory event.
        Vm.Log memory created = logs[logs.length - 1];
        require(created.emitter == address(factory), "Factory should emit CollectionCreated");
        require(created.topics[0] == CollectionFactory.CollectionCreated.selector, "Incorrect event");
        require(created.topics[1] == bytes32(uint256(uint160(address(collection)))), "Incorrect event collection");
        require(created.topics[2] == bytes32(uint256(uint160(CREATOR))), "Incorrect event creator");
        require(
            keccak256(created.data) == keccak256(abi.encode("Test Cards", "CARD", ROYALTY_BPS)),
            "Incorrect collection metadata in event"
        );
    }

    function testMintStoresOwnerAndMetadata() public {
        Collection collection = _createCollection();
        vm.expectRevert(abi.encodeWithSelector(Ownable.OwnableUnauthorizedAccount.selector, address(this)));
        collection.mint(METADATA_URI);

        vm.prank(CREATOR);
        uint256 tokenId = collection.mint(METADATA_URI);

        require(tokenId == 1, "Incorrect first token ID");
        require(collection.ownerOf(tokenId) == CREATOR, "Creator should own the NFT");
        require(keccak256(bytes(collection.tokenURI(tokenId))) == keccak256(bytes(METADATA_URI)), "Incorrect URI");
    }

    function _createCollection() private returns (Collection) {
        vm.prank(CREATOR);
        return Collection(factory.createCollection("Test Cards", "CARD", ROYALTY_BPS));
    }
}

contract MarketplaceTest is TestSetup {
    address private constant SELLER = address(0x5E11);
    address private constant BUYER = address(0xB0B);
    uint256 private constant PRICE = 1 ether;

    Marketplace private marketplace;
    Collection private collection;
    uint256 private tokenId;

    function setUp() public {
        marketplace = new Marketplace();
        collection = new Collection("Test Cards", "CARD", CREATOR, ROYALTY_BPS);
        vm.prank(CREATOR);
        tokenId = collection.mint(METADATA_URI);
    }

    function testListRequiresApprovalAndEscrowsToken() public {
        vm.expectRevert(
            abi.encodeWithSelector(IERC721Errors.ERC721InsufficientApproval.selector, address(marketplace), tokenId)
        );
        vm.prank(CREATOR);
        marketplace.list(address(collection), tokenId, PRICE);

        _approve(CREATOR);
        vm.expectEmit(true, true, true, true, address(marketplace));
        emit Marketplace.Listed(address(collection), tokenId, CREATOR, PRICE);
        vm.prank(CREATOR);
        marketplace.list(address(collection), tokenId, PRICE);

        (address seller, uint256 price) = marketplace.listings(address(collection), tokenId);
        require(seller == CREATOR && price == PRICE, "Incorrect listing");
        require(collection.ownerOf(tokenId) == address(marketplace), "Marketplace should hold the NFT");
    }

    function testBuyResalePaysCreatorRoyaltyAndSellerProceeds() public {
        _list(CREATOR);
        vm.deal(SELLER, PRICE);
        vm.prank(SELLER);
        marketplace.buy{value: PRICE}(address(collection), tokenId);
        _list(SELLER);

        uint256 royalty = 0.05 ether;
        uint256 creatorBalance = CREATOR.balance;
        uint256 sellerBalance = SELLER.balance;
        vm.deal(BUYER, PRICE);

        vm.expectRevert(abi.encodeWithSelector(Marketplace.IncorrectPayment.selector, PRICE, PRICE - 1));
        vm.prank(BUYER);
        marketplace.buy{value: PRICE - 1}(address(collection), tokenId);

        vm.expectEmit(true, true, true, true, address(marketplace));
        emit Marketplace.Sale(address(collection), tokenId, BUYER, SELLER, PRICE, CREATOR, royalty);
        vm.prank(BUYER);
        marketplace.buy{value: PRICE}(address(collection), tokenId);

        require(collection.ownerOf(tokenId) == BUYER, "Buyer should own the NFT");
        require(CREATOR.balance == creatorBalance + royalty, "Creator should receive 5%");
        require(SELLER.balance == sellerBalance + PRICE - royalty, "Seller should receive 95%");
        _assertListingCleared();
    }

    function testCancelReturnsTokenAndClearsListing() public {
        _list(CREATOR);
        vm.expectRevert(Marketplace.NotSeller.selector);
        vm.prank(BUYER);
        marketplace.cancelListing(address(collection), tokenId);

        vm.expectEmit(true, true, true, true, address(marketplace));
        emit Marketplace.ListingCancelled(address(collection), tokenId, CREATOR);
        vm.prank(CREATOR);
        marketplace.cancelListing(address(collection), tokenId);

        require(collection.ownerOf(tokenId) == CREATOR, "Seller should get the NFT back");
        _assertListingCleared();
    }

    function _approve(address seller) private {
        vm.prank(seller);
        collection.setApprovalForAll(address(marketplace), true);
    }

    function _list(address seller) private {
        _approve(seller);
        vm.prank(seller);
        marketplace.list(address(collection), tokenId, PRICE);
    }

    function _assertListingCleared() private view {
        (address seller, uint256 price) = marketplace.listings(address(collection), tokenId);
        require(seller == address(0) && price == 0, "Listing should be cleared");
    }
}
