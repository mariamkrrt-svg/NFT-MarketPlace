// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {IERC2981} from "@openzeppelin/contracts/interfaces/IERC2981.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {ERC165Checker} from "@openzeppelin/contracts/utils/introspection/ERC165Checker.sol";

contract Marketplace is ReentrancyGuard {
    struct Listing {
        address seller;
        uint256 price;
    }

    error InvalidPrice();
    error AlreadyListed();
    error ListingNotFound();
    error NotSeller();
    error IncorrectPayment(uint256 expected, uint256 received);
    error InvalidRoyalty();
    error PaymentFailed(address recipient);

    event Listed(address indexed collection, uint256 indexed tokenId, address indexed seller, uint256 price);
    event Sale(
        address indexed collection,
        uint256 indexed tokenId,
        address indexed buyer,
        address seller,
        uint256 price,
        address royaltyRecipient,
        uint256 royaltyAmount
    );
    event ListingCancelled(address indexed collection, uint256 indexed tokenId, address indexed seller);

    mapping(address collection => mapping(uint256 tokenId => Listing)) public listings;

    /// @notice Lists a token at a fixed price in wei and holds it until sale or cancellation.
    /// @dev The seller must approve this marketplace to transfer the token.
    function list(address collection, uint256 tokenId, uint256 price) external nonReentrant {
        if (price == 0) revert InvalidPrice();
        if (listings[collection][tokenId].seller != address(0)) revert AlreadyListed();

        listings[collection][tokenId] = Listing({seller: msg.sender, price: price});
        IERC721(collection).transferFrom(msg.sender, address(this), tokenId);

        emit Listed(collection, tokenId, msg.sender, price);
    }

    /// @notice Buys a listed token for its exact asking price, including any ERC-2981 royalty.
    function buy(address collection, uint256 tokenId) external payable nonReentrant {
        Listing memory listing = listings[collection][tokenId];
        if (listing.seller == address(0)) revert ListingNotFound();
        if (msg.value != listing.price) revert IncorrectPayment(listing.price, msg.value);

        delete listings[collection][tokenId];

        address royaltyRecipient;
        uint256 royaltyAmount;
        if (ERC165Checker.supportsInterface(collection, type(IERC2981).interfaceId)) {
            (royaltyRecipient, royaltyAmount) = IERC2981(collection).royaltyInfo(tokenId, listing.price);
            if (royaltyAmount > listing.price || (royaltyAmount != 0 && royaltyRecipient == address(0))) {
                revert InvalidRoyalty();
            }
        }

        IERC721(collection).safeTransferFrom(address(this), msg.sender, tokenId);
        _pay(royaltyRecipient, royaltyAmount);
        _pay(listing.seller, listing.price - royaltyAmount);

        emit Sale(collection, tokenId, msg.sender, listing.seller, listing.price, royaltyRecipient, royaltyAmount);
    }

    /// @notice Cancels a listing and returns the token to its seller.
    function cancelListing(address collection, uint256 tokenId) external nonReentrant {
        address seller = listings[collection][tokenId].seller;
        if (seller == address(0)) revert ListingNotFound();
        if (msg.sender != seller) revert NotSeller();

        delete listings[collection][tokenId];
        IERC721(collection).safeTransferFrom(address(this), seller, tokenId);

        emit ListingCancelled(collection, tokenId, seller);
    }

    function _pay(address recipient, uint256 amount) private {
        if (amount == 0) return;

        (bool success, ) = payable(recipient).call{value: amount}("");
        if (!success) revert PaymentFailed(recipient);
    }
}
