import { randomUUID } from "node:crypto";
import { rename, rm, writeFile } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
import hre from "hardhat";

const deploymentFile = new URL("../shared/deployments.json", import.meta.url);

async function deployContract(provider, from, artifact) {
  const transactionHash = await provider.request({
    method: "eth_sendTransaction",
    params: [{ from, data: artifact.bytecode }],
  });

  const deadline = Date.now() + 30_000;
  while (Date.now() < deadline) {
    const receipt = await provider.request({
      method: "eth_getTransactionReceipt",
      params: [transactionHash],
    });
    if (receipt) {
      if (receipt.status !== "0x1" || !receipt.contractAddress) {
        throw new Error(`${artifact.contractName} deployment failed: ${transactionHash}`);
      }
      return {
        address: receipt.contractAddress,
        abi: artifact.abi,
        deployBlock: Number(receipt.blockNumber),
        transactionHash,
      };
    }
    await delay(250);
  }
  throw new Error(`Timed out waiting for ${artifact.contractName} deployment: ${transactionHash}`);
}

const connection = await hre.network.create();
try {
  if (connection.networkName !== "localhost") {
    throw new Error("Use npm run deploy:local to deploy to the local Hardhat node.");
  }

  const { provider } = connection;
  const [chain, clientVersion, accounts, collection, factory, marketplace] = await Promise.all([
    provider.request({ method: "eth_chainId" }),
    provider.request({ method: "web3_clientVersion" }),
    provider.request({ method: "eth_accounts" }),
    hre.artifacts.readArtifact("Collection"),
    hre.artifacts.readArtifact("CollectionFactory"),
    hre.artifacts.readArtifact("Marketplace"),
  ]);

  const chainId = Number(chain);
  if (chainId !== 31337 || !clientVersion.startsWith("HardhatNetwork/")) {
    throw new Error("Expected a local Hardhat node on chain ID 31337.");
  }
  const [deployer] = accounts;
  if (!deployer) throw new Error("The local Hardhat node has no unlocked accounts.");

  const factoryDeployment = await deployContract(provider, deployer, factory);
  const marketplaceDeployment = await deployContract(provider, deployer, marketplace);
  const deployment = {
    chainId,
    deployBlock: Math.min(factoryDeployment.deployBlock, marketplaceDeployment.deployBlock),
    contracts: {
      CollectionFactory: factoryDeployment,
      Marketplace: marketplaceDeployment,
      Collection: { abi: collection.abi },
    },
  };

  const temporaryFile = new URL(`deployments.${randomUUID()}.tmp`, deploymentFile);
  try {
    await writeFile(temporaryFile, JSON.stringify(deployment, null, 2) + "\n");
    await rename(temporaryFile, deploymentFile);
  } finally {
    await rm(temporaryFile, { force: true });
  }

  console.log(`CollectionFactory: ${factoryDeployment.address} (block ${factoryDeployment.deployBlock})`);
  console.log(`Marketplace: ${marketplaceDeployment.address} (block ${marketplaceDeployment.deployBlock})`);
  console.log(`Saved shared/deployments.json (starting block ${deployment.deployBlock})`);
} finally {
  await connection.close();
}
