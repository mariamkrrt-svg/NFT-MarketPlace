# NFT Marketplace

Solidity smart contracts for creating NFT collections and trading ERC-721 tokens at fixed prices, with ERC-2981 royalties.

## Features

- Create collections with the caller as owner and royalty recipient.
- Mint NFTs with a metadata URI as the collection owner.
- List NFTs in marketplace escrow, buy them with the exact asking price, or cancel a listing.
- Pay supported creator royalties when a token is sold.

## Requirements

- Node.js 22.10 or later supported by Hardhat 3
- npm

## Setup

From the project directory, install the locked dependencies:

```sh
npm ci
```

Build the contracts and run the Solidity tests:

```sh
npm run build
npm test
```

The project uses Hardhat 3, Solidity 0.8.28, and OpenZeppelin Contracts.

## Local deployment

Start a local Hardhat node:

```sh
npm run node
```

In a second terminal, from the same project directory:

```sh
npm run deploy:local
```

The deployment script requires the local Hardhat node at `http://127.0.0.1:8545` with chain ID `31337`. It deploys `CollectionFactory` and `Marketplace`, then writes their addresses, ABIs, and deployment blocks to `shared/deployments.json`. Collections are deployed through the factory. Run the deployment again after resetting the local chain.

## Project structure

```text
contracts/            NFT collection, collection factory, and marketplace
scripts/deploy.js     Local deployment script
test/                 Solidity tests
shared/               Generated local deployment data (ignored by Git)
hardhat.config.js     Compiler and network configuration
```

The current project contains the smart contract backend. The local `frontend/` and `indexer/` directories are empty placeholders and are not included in Git.

## Files excluded from Git

Dependencies, build artifacts, caches, local deployment output, environment files, logs, and the downloaded Git installer are ignored. Keep credentials and wallet private keys out of committed files.
