// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721Royalty} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721Royalty.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {ERC721Utils} from "@openzeppelin/contracts/token/ERC721/utils/ERC721Utils.sol";

contract Collection is ERC721, ERC721URIStorage, ERC721Royalty, Ownable {
    error EmptyMetadataURI();

    uint256 private _nextTokenId = 1;

    /// @param creator The initial collection owner and royalty recipient.
    /// @param royaltyBps The royalty in basis points, where 100 is 1%.
    constructor(
        string memory name_,
        string memory symbol_,
        address creator,
        uint96 royaltyBps
    ) ERC721(name_, symbol_) Ownable(creator) {
        _setDefaultRoyalty(creator, royaltyBps);
    }

    /// @notice Mints a card to the collection owner using its metadata URI.
    function mint(string calldata metadataURI) external onlyOwner returns (uint256 tokenId) {
        if (bytes(metadataURI).length == 0) revert EmptyMetadataURI();

        tokenId = _nextTokenId++;
        address recipient = _msgSender();
        _mint(recipient, tokenId);
        _setTokenURI(tokenId, metadataURI);

        // Contract wallets can read the URI from their receiver callback.
        ERC721Utils.checkOnERC721Received(recipient, address(0), recipient, tokenId, "");
    }

    function tokenURI(uint256 tokenId) public view override(ERC721, ERC721URIStorage) returns (string memory) {
        return super.tokenURI(tokenId);
    }

    function supportsInterface(
        bytes4 interfaceId
    ) public view override(ERC721, ERC721URIStorage, ERC721Royalty) returns (bool) {
        return super.supportsInterface(interfaceId);
    }
}
