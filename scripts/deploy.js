const { ethers, network } = require("hardhat");

async function main() {
  const [deployer] = await ethers.getSigners();
  const chain = await ethers.provider.getNetwork();

  console.log(`Deploying CredentialRegistry to ${network.name} (chainId: ${chain.chainId})...`);
  console.log(`Deployer address: ${deployer.address}`);

  const CredentialRegistry = await ethers.getContractFactory("CredentialRegistry");
  const registry = await CredentialRegistry.deploy();
  await registry.waitForDeployment();

  const contractAddress = await registry.getAddress();
  const deployTx = registry.deploymentTransaction();

  console.log(`CredentialRegistry deployed to: ${contractAddress}`);
  if (deployTx) {
    console.log(`Transaction hash: ${deployTx.hash}`);
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});