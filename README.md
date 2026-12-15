# CYB433 Group 19 — Academic Credentials Registry

## Group Members
| Name | Student ID |
| --- | --- |
| Member 1 | 4405370 |
| Member 2 | 4503274 |
| Member 3 | 4500005 |
| Member 4 | 4505761 |
| Member 5 | 4505769 |
| Member 6 | 4503501 |

## Deployment Details (Sepolia Testnet)
- **Contract Address:** `TBD`
- **Verified Etherscan Link:** `TBD`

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
