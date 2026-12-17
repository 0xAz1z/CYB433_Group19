# CYB433 Group 19 — Academic Credentials Registry

## Group Members
| Name | Student ID |
| --- | --- |
| Osama Almaghthawi | 4405370 |
| Abdulrhman Alblowi | 4503274 |
| Abdulaziz Alharbi | 4500005 |
| Omar Alhoshah | 4505761 |
| Youssef Attia | 4505769 |
| Yousef Alharbi | 4503501 |

## Deployment Details (Sepolia Testnet)
- **Network:** Ethereum Sepolia
- **Chain ID:** 11155111
- **Contract Name:** CredentialRegistry
- **Contract Address:** `0x5f40200E3F68B9dd9682D473CD8A75AE30B40CD6`
- **Deployer Address:** `0x00d39A8E2B01b3806F516Cd26F0A96F166603c61`
- **Deployment Transaction:** [View Transaction](https://sepolia.etherscan.io/tx/0xfd095cda11584eae9478b973c3c9b137fa445a7d9bfdb1fc6552a9e33b93fd6b)
- **Verified Etherscan Link:** [CredentialRegistry](https://sepolia.etherscan.io/address/0x5f40200E3F68B9dd9682D473CD8A75AE30B40CD6#code)
- **Verification Status:** Source Code Verified (Exact Match)
- **Compiler Version:** Solidity 0.8.24
- **Optimization:** Enabled (200 runs)
- **License:** MIT


## Live Transactions (Sepolia Testnet)

### Transaction 1 - authorize issuer

- **Function:** `addIssuer()`
- **Status:** Successful
- **Result:** The administrator's wallet was authorized as an issuer.
- **Transaction Hash:** `0x27dd67e4843b177b57be34b852f8106d316f8f1f57e0fbce7fabdf9c6bd87603`
- [View on Etherscan](https://sepolia.etherscan.io/tx/0x27dd67e4843b177b57be34b852f8106d316f8f1f57e0fbce7fabdf9c6bd87603)

### Transaction 2 - issue credential

- **Function:** `issueCredential()`
- **Status:** Successful
- **Result:** An academic credential was issued and verified as Active.
- **Transaction Hash:** `0x469203ee70c80f95fb354b95a98a2b25cb14e96c894365ef51536b68033e5803`
- [View on Etherscan](https://sepolia.etherscan.io/tx/0x469203ee70c80f95fb354b95a98a2b25cb14e96c894365ef51536b68033e5803)

### Transaction 3 - revoke credential

- **Function:** `revokeCredential()`
- **Status:** Successful
- **Result:** The academic credential was revoked and was no longer considered valid.
- **Transaction Hash:** `0x0cf0e1e1b293e2cd84957ac3bf9fb98b379bfcefb60f36d49a41d06154e7616e`
- [View on Etherscan](https://sepolia.etherscan.io/tx/0x0cf0e1e1b293e2cd84957ac3bf9fb98b379bfcefb60f36d49a41d06154e7616e)

### Demonstration Results 


| Operation | Result |
| --- | --- |
| Issuer authorization before transaction | False |
| Issuer authorization after transaction | True |
| Credential verification after issuance | True |
| Credential status after issuance | Active (1) |
| Credential verification after revocation | False |
| Credential status after revocation | Revoked (3) |

All three write transactions were successful and returned transaction status 1.

## How to Run

### 1. Install Dependencies
```bash
npm install
```

### 2. Configure Environment (for Sepolia deployment only)
Copy `.env.example` to `.env` and fill in your values (never commit `.env`):
```bash
cp .env.example .env
```

### 3. Run Unit Tests
```bash
npm test
```

### 4. Run Coverage
```bash
npm run coverage
```

### 5. Run Gas Report
```bash
REPORT_GAS=true npx hardhat test
```
