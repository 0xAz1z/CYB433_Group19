const { expect } = require("chai");
const { ethers } = require("hardhat");
const {
  loadFixture,
  time,
} = require("@nomicfoundation/hardhat-network-helpers");

const Status = {
  None: 0n,
  Active: 1n,
  Suspended: 2n,
  Revoked: 3n,
  Expired: 4n,
};

const credentialId = ethers.id("test-credential-001");
const unknownId = ethers.id("test-credential-missing");
const dataHash = ethers.id("synthetic off-chain degree commitment");
const otherHash = ethers.id("different off-chain degree commitment");
const cid = "bafybeigdyrzt5sfp7udm7hu76uh7y26nf3uudrd2u4ipgx6bn7jsdm5u4e";
const reason = "Academic review";

async function deployRegistry() {
  const [admin, issuer, otherIssuer, outsider] = await ethers.getSigners();
  const registry = await ethers.deployContract("CredentialRegistry");
  await registry.waitForDeployment();
  return { registry, admin, issuer, otherIssuer, outsider };
}

async function withIssuers() {
  const context = await deployRegistry();
  const { registry, issuer, otherIssuer } = context;
  await registry.addIssuer(issuer.address);
  await registry.addIssuer(otherIssuer.address);
  return context;
}

async function withCredential() {
  const context = await withIssuers();
  const { registry, issuer } = context;
  const tx = await registry
    .connect(issuer)
    .issueCredential(credentialId, dataHash, cid, 0);
  const receipt = await tx.wait();
  const issuedAt = BigInt((await ethers.provider.getBlock(receipt.blockNumber)).timestamp);
  return { ...context, issuedAt };
}

async function withExpiringCredential() {
  const context = await withIssuers();
  const { registry, issuer } = context;
  const expiresAt = (await time.latest()) + 3600;
  await registry.connect(issuer).issueCredential(credentialId, dataHash, cid, expiresAt);
  return { ...context, expiresAt };
}

describe("CredentialRegistry", function () {
  describe("role management", function () {
    it("sets the deployer as admin and emits AdminTransferred", async function () {
      const { registry, admin } = await loadFixture(deployRegistry);
      expect(await registry.admin()).to.equal(admin.address);
      await expect(registry.deploymentTransaction())
        .to.emit(registry, "AdminTransferred")
        .withArgs(ethers.ZeroAddress, admin.address);
    });

    it("lets the admin add and remove an issuer and emits both events", async function () {
      const { registry, admin, issuer } = await loadFixture(deployRegistry);
      await expect(registry.addIssuer(issuer.address))
        .to.emit(registry, "IssuerAdded")
        .withArgs(issuer.address, admin.address);
      expect(await registry.authorizedIssuers(issuer.address)).to.equal(true);

      await expect(registry.removeIssuer(issuer.address))
        .to.emit(registry, "IssuerRemoved")
        .withArgs(issuer.address, admin.address);
      expect(await registry.authorizedIssuers(issuer.address)).to.equal(false);
      await expect(registry.connect(issuer).issueCredential(credentialId, dataHash, cid, 0))
        .to.be.revertedWithCustomError(registry, "UnauthorizedIssuer")
        .withArgs(issuer.address);
    });

    for (const method of ["addIssuer", "removeIssuer", "transferAdmin"]) {
      it(`rejects an unauthorized caller to ${method}`, async function () {
        const { registry, issuer, outsider } = await loadFixture(withIssuers);
        await expect(registry.connect(outsider)[method](issuer.address))
          .to.be.revertedWithCustomError(registry, "UnauthorizedAdmin")
          .withArgs(outsider.address);
      });

      it(`rejects a zero address in ${method}`, async function () {
        const { registry } = await loadFixture(deployRegistry);
        await expect(registry[method](ethers.ZeroAddress))
          .to.be.revertedWithCustomError(registry, "ZeroAddress");
      });
    }

    it("rejects adding the same issuer twice", async function () {
      const { registry, issuer } = await loadFixture(withIssuers);
      await expect(registry.addIssuer(issuer.address))
        .to.be.revertedWithCustomError(registry, "IssuerAlreadyAuthorized")
        .withArgs(issuer.address);
    });

    it("rejects removing an address that is not an issuer", async function () {
      const { registry, outsider } = await loadFixture(withIssuers);
      await expect(registry.removeIssuer(outsider.address))
        .to.be.revertedWithCustomError(registry, "IssuerNotAuthorized")
        .withArgs(outsider.address);
    });

    it("transfers admin powers and removes them from the previous admin", async function () {
      const { registry, admin, issuer, outsider } = await loadFixture(deployRegistry);
      await expect(registry.transferAdmin(outsider.address))
        .to.emit(registry, "AdminTransferred")
        .withArgs(admin.address, outsider.address);
      expect(await registry.admin()).to.equal(outsider.address);
      await expect(registry.addIssuer(issuer.address))
        .to.be.revertedWithCustomError(registry, "UnauthorizedAdmin")
        .withArgs(admin.address);
      await registry.connect(outsider).addIssuer(issuer.address);
      expect(await registry.authorizedIssuers(issuer.address)).to.equal(true);
    });
  });

  describe("issuance and verification", function () {
    it("issues a credential, emits its metadata, and updates both counters", async function () {
      const { registry, issuer, otherIssuer } = await loadFixture(withIssuers);
      expect(await registry.totalCredentials()).to.equal(0n);

      await expect(registry.connect(issuer).issueCredential(credentialId, dataHash, cid, 0))
        .to.emit(registry, "CredentialIssued")
        .withArgs(credentialId, issuer.address, dataHash, cid, 0);

      const record = await registry.getCredential(credentialId);
      expect(record.dataHash).to.equal(dataHash);
      expect(record.ipfsCid).to.equal(cid);
      expect(record.issuer).to.equal(issuer.address);
      expect(record.issuedAt).to.equal(BigInt(await time.latest()));
      expect(record.expiresAt).to.equal(0n);
      expect(record.revokedAt).to.equal(0n);
      expect(record.status).to.equal(Status.Active);
      expect(record.statusReason).to.equal("");
      expect(await registry.totalCredentials()).to.equal(1n);
      expect(await registry.issuerCredentialCount(issuer.address)).to.equal(1n);
      expect(await registry.issuerCredentialCount(otherIssuer.address)).to.equal(0n);
    });

    it("requires issuer authorization even for the admin", async function () {
      const { registry, admin } = await loadFixture(withIssuers);
      await expect(registry.issueCredential(credentialId, dataHash, cid, 0))
        .to.be.revertedWithCustomError(registry, "UnauthorizedIssuer")
        .withArgs(admin.address);
    });

    const invalidInputs = [
      { label: "zero credential ID", args: [ethers.ZeroHash, dataHash, cid, 0], error: "InvalidCredentialId" },
      { label: "zero data hash", args: [credentialId, ethers.ZeroHash, cid, 0], error: "InvalidDataHash" },
      { label: "empty CID", args: [credentialId, dataHash, "", 0], error: "InvalidIpfsCid" },
    ];

    for (const { label, args, error } of invalidInputs) {
      it(`rejects a credential with ${label}`, async function () {
        const { registry, issuer } = await loadFixture(withIssuers);
        await expect(registry.connect(issuer).issueCredential(...args))
          .to.be.revertedWithCustomError(registry, error);
      });
    }

    it("rejects an expiration equal to the issuance block timestamp", async function () {
      const { registry, issuer } = await loadFixture(withIssuers);
      const timestamp = (await time.latest()) + 60;
      await time.setNextBlockTimestamp(timestamp);
      await expect(registry.connect(issuer).issueCredential(credentialId, dataHash, cid, timestamp))
        .to.be.revertedWithCustomError(registry, "InvalidExpiration")
        .withArgs(timestamp, timestamp);
    });

    it("rejects a duplicate ID across issuers without changing the record or counters", async function () {
      const { registry, issuer, otherIssuer } = await loadFixture(withCredential);
      await expect(registry.connect(otherIssuer).issueCredential(credentialId, otherHash, cid, 0))
        .to.be.revertedWithCustomError(registry, "CredentialAlreadyExists")
        .withArgs(credentialId);
      expect((await registry.getCredential(credentialId)).dataHash).to.equal(dataHash);
      expect(await registry.totalCredentials()).to.equal(1n);
      expect(await registry.issuerCredentialCount(issuer.address)).to.equal(1n);
      expect(await registry.issuerCredentialCount(otherIssuer.address)).to.equal(0n);
    });

    it("lets a public verifier check a matching commitment and read issuance metadata", async function () {
      const { registry, issuer, outsider, issuedAt } = await loadFixture(withCredential);
      expect(await registry.connect(outsider).verifyCredential(credentialId, dataHash))
        .to.deep.equal([true, Status.Active, issuer.address, issuedAt, 0n]);
    });

    it("rejects a mismatched commitment while reporting the record as Active", async function () {
      const { registry } = await loadFixture(withCredential);
      const result = await registry.verifyCredential(credentialId, otherHash);
      expect(result.isValid).to.equal(false);
      expect(result.effectiveStatus).to.equal(Status.Active);
    });

    it("returns None and default metadata for an unknown nonzero ID", async function () {
      const { registry } = await loadFixture(withCredential);
      expect(await registry.verifyCredential(unknownId, dataHash))
        .to.deep.equal([false, Status.None, ethers.ZeroAddress, 0n, 0n]);
      expect(await registry.getCredential(unknownId))
        .to.deep.equal([ethers.ZeroHash, "", ethers.ZeroAddress, 0n, 0n, 0n, Status.None, ""]);
    });

    it("rejects a zero credential ID in both public readers", async function () {
      const { registry } = await loadFixture(deployRegistry);
      await expect(registry.getCredential(ethers.ZeroHash))
        .to.be.revertedWithCustomError(registry, "InvalidCredentialId");
      await expect(registry.verifyCredential(ethers.ZeroHash, dataHash))
        .to.be.revertedWithCustomError(registry, "InvalidCredentialId");
    });

    it("rejects a zero expected hash in verification", async function () {
      const { registry } = await loadFixture(withCredential);
      await expect(registry.verifyCredential(credentialId, ethers.ZeroHash))
        .to.be.revertedWithCustomError(registry, "InvalidDataHash");
    });
  });

  describe("suspension, reinstatement, and revocation", function () {
    for (const method of ["suspendCredential", "revokeCredential"]) {
      it(`blocks a different authorized issuer from calling ${method}`, async function () {
        const { registry, otherIssuer } = await loadFixture(withCredential);
        await expect(registry.connect(otherIssuer)[method](credentialId, reason))
          .to.be.revertedWithCustomError(registry, "UnauthorizedActor")
          .withArgs(otherIssuer.address);
      });

      it(`rejects an empty reason in ${method}`, async function () {
        const { registry, issuer } = await loadFixture(withCredential);
        await expect(registry.connect(issuer)[method](credentialId, ""))
          .to.be.revertedWithCustomError(registry, "EmptyReason");
      });

      it(`rejects an unknown ID in ${method}`, async function () {
        const { registry } = await loadFixture(withCredential);
        await expect(registry[method](unknownId, reason))
          .to.be.revertedWithCustomError(registry, "CredentialNotFound")
          .withArgs(unknownId);
      });
    }

    it("lets the original issuer suspend an active credential", async function () {
      const { registry, issuer } = await loadFixture(withCredential);
      await expect(registry.connect(issuer).suspendCredential(credentialId, reason))
        .to.emit(registry, "CredentialSuspended")
        .withArgs(credentialId, issuer.address, reason);
      const record = await registry.getCredential(credentialId);
      expect(record.status).to.equal(Status.Suspended);
      expect(record.statusReason).to.equal(reason);
      const result = await registry.verifyCredential(credentialId, dataHash);
      expect(result.isValid).to.equal(false);
      expect(result.effectiveStatus).to.equal(Status.Suspended);
    });

    it("rejects suspending an already suspended credential", async function () {
      const { registry } = await loadFixture(withCredential);
      await registry.suspendCredential(credentialId, reason);
      await expect(registry.suspendCredential(credentialId, reason))
        .to.be.revertedWithCustomError(registry, "InvalidCredentialStatus")
        .withArgs(credentialId, Status.Suspended, Status.Active);
    });

    it("lets the admin reinstate a suspended credential and clears its reason", async function () {
      const { registry, admin } = await loadFixture(withCredential);
      await registry.suspendCredential(credentialId, reason);
      await expect(registry.reinstateCredential(credentialId))
        .to.emit(registry, "CredentialReinstated")
        .withArgs(credentialId, admin.address);
      const record = await registry.getCredential(credentialId);
      expect(record.status).to.equal(Status.Active);
      expect(record.statusReason).to.equal("");
      expect((await registry.verifyCredential(credentialId, dataHash)).isValid).to.equal(true);
    });

    it("blocks the original issuer from reinstating a credential", async function () {
      const { registry, issuer } = await loadFixture(withCredential);
      await registry.suspendCredential(credentialId, reason);
      await expect(registry.connect(issuer).reinstateCredential(credentialId))
        .to.be.revertedWithCustomError(registry, "UnauthorizedAdmin")
        .withArgs(issuer.address);
    });

    it("rejects reinstatement of an unknown credential", async function () {
      const { registry } = await loadFixture(withCredential);
      await expect(registry.reinstateCredential(unknownId))
        .to.be.revertedWithCustomError(registry, "CredentialNotFound")
        .withArgs(unknownId);
    });

    it("rejects reinstatement of an active credential", async function () {
      const { registry } = await loadFixture(withCredential);
      await expect(registry.reinstateCredential(credentialId))
        .to.be.revertedWithCustomError(registry, "InvalidCredentialStatus")
        .withArgs(credentialId, Status.Active, Status.Suspended);
    });

    it("lets the original issuer revoke an active credential and records the timestamp", async function () {
      const { registry, issuer } = await loadFixture(withCredential);
      await expect(registry.connect(issuer).revokeCredential(credentialId, reason))
        .to.emit(registry, "CredentialRevoked")
        .withArgs(credentialId, issuer.address, reason);
      const record = await registry.getCredential(credentialId);
      expect(record.status).to.equal(Status.Revoked);
      expect(record.revokedAt).to.equal(BigInt(await time.latest()));
      expect(record.statusReason).to.equal(reason);
      const result = await registry.verifyCredential(credentialId, dataHash);
      expect(result.isValid).to.equal(false);
      expect(result.effectiveStatus).to.equal(Status.Revoked);
    });

    it("lets the admin revoke a suspended credential", async function () {
      const { registry, admin } = await loadFixture(withCredential);
      await registry.suspendCredential(credentialId, reason);
      await expect(registry.revokeCredential(credentialId, "Credential withdrawn"))
        .to.emit(registry, "CredentialRevoked")
        .withArgs(credentialId, admin.address, "Credential withdrawn");
      expect((await registry.getCredential(credentialId)).status).to.equal(Status.Revoked);
    });

    it("rejects repeat revocation and reinstatement of a revoked credential", async function () {
      const { registry } = await loadFixture(withCredential);
      await registry.revokeCredential(credentialId, reason);
      await expect(registry.revokeCredential(credentialId, reason))
        .to.be.revertedWithCustomError(registry, "InvalidCredentialStatus")
        .withArgs(credentialId, Status.Revoked, Status.Active);
      await expect(registry.reinstateCredential(credentialId))
        .to.be.revertedWithCustomError(registry, "InvalidCredentialStatus")
        .withArgs(credentialId, Status.Revoked, Status.Suspended);
    });
  });

  describe("expiration", function () {
    it("reports expiry at the exact timestamp without changing stored status", async function () {
      const { registry, expiresAt } = await loadFixture(withExpiringCredential);
      await time.increaseTo(expiresAt - 1);
      const before = await registry.verifyCredential(credentialId, dataHash);
      expect(before.isValid).to.equal(true);
      expect(before.effectiveStatus).to.equal(Status.Active);
      expect(before.expiresAt).to.equal(BigInt(expiresAt));

      await time.increaseTo(expiresAt);
      const after = await registry.verifyCredential(credentialId, dataHash);
      expect(after.isValid).to.equal(false);
      expect(after.effectiveStatus).to.equal(Status.Expired);
      expect((await registry.getCredential(credentialId)).status).to.equal(Status.Active);
    });

    it("lets a public caller persist expiry and emits CredentialExpired", async function () {
      const { registry, expiresAt, outsider } = await loadFixture(withExpiringCredential);
      await time.setNextBlockTimestamp(expiresAt);
      await expect(registry.connect(outsider).markExpired(credentialId))
        .to.emit(registry, "CredentialExpired")
        .withArgs(credentialId);
      const record = await registry.getCredential(credentialId);
      expect(record.status).to.equal(Status.Expired);
      expect(record.statusReason).to.equal("Expired");
      await expect(registry.markExpired(credentialId))
        .to.be.revertedWithCustomError(registry, "InvalidCredentialStatus")
        .withArgs(credentialId, Status.Expired, Status.Active);
    });

    it("rejects marking a credential expired before its deadline", async function () {
      const { registry, expiresAt } = await loadFixture(withExpiringCredential);
      await time.setNextBlockTimestamp(expiresAt - 1);
      await expect(registry.markExpired(credentialId))
        .to.be.revertedWithCustomError(registry, "CredentialNotExpired")
        .withArgs(credentialId, expiresAt);
    });

    it("rejects marking a non-expiring credential as expired", async function () {
      const { registry } = await loadFixture(withCredential);
      await expect(registry.markExpired(credentialId))
        .to.be.revertedWithCustomError(registry, "CredentialNotExpired")
        .withArgs(credentialId, 0);
    });

    it("rejects marking an unknown credential as expired", async function () {
      const { registry } = await loadFixture(withCredential);
      await expect(registry.markExpired(unknownId))
        .to.be.revertedWithCustomError(registry, "CredentialNotFound")
        .withArgs(unknownId);
    });
  });
});
