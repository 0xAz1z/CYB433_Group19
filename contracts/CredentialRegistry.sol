// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title CredentialRegistry
 * @notice Academic Credentials Registry for issuing, verifying, suspending,
 *         expiring, and revoking university degrees without storing plain-text PII.
 * @dev Core contract structure, data model, lifecycle functions, and events
 *      authored by Abdulaziz Haya Alharbi 4500005.
 */
contract CredentialRegistry {
    /// @notice Lifecycle states of an academic credential.
    enum CredentialStatus {
        None,
        Active,
        Suspended,
        Revoked,
        Expired
    }

    /// @notice On-chain record for a single academic credential (no plain-text PII).
    struct Credential {
        bytes32 dataHash;
        string ipfsCid;
        address issuer;
        uint64 issuedAt;
        uint64 expiresAt;
        uint64 revokedAt;
        CredentialStatus status;
        string statusReason;
    }

    /// @notice University chief administrator (manages authorized issuers).
    address public admin;

    /// @notice Total number of issued credentials tracked by the registry.
    uint256 public totalCredentials;

    /// @notice Tracks accredited faculty/registrar addresses permitted to issue credentials.
    mapping(address => bool) public authorizedIssuers;

    /// @notice Number of credentials issued by each authorized issuer.
    mapping(address => uint256) public issuerCredentialCount;

    /// @notice Maps a unique credential identifier to its Credential record.
    mapping(bytes32 => Credential) private credentials;

    // -------------------------------------------------------------------------
    // Events (every state change emits an event)
    // -------------------------------------------------------------------------

    event AdminTransferred(address indexed previousAdmin, address indexed newAdmin);
    event IssuerAdded(address indexed issuer, address indexed addedBy);
    event IssuerRemoved(address indexed issuer, address indexed removedBy);

    event CredentialIssued(
        bytes32 indexed credentialId,
        address indexed issuer,
        bytes32 dataHash,
        string ipfsCid,
        uint64 expiresAt
    );

    event CredentialSuspended(
        bytes32 indexed credentialId,
        address indexed actor,
        string reason
    );

    event CredentialReinstated(
        bytes32 indexed credentialId,
        address indexed admin
    );

    event CredentialRevoked(
        bytes32 indexed credentialId,
        address indexed actor,
        string reason
    );

    event CredentialExpired(bytes32 indexed credentialId);

    // -------------------------------------------------------------------------
    // Constructor
    // -------------------------------------------------------------------------

    constructor() {
        admin = msg.sender;
        emit AdminTransferred(address(0), msg.sender);
    }

    // -------------------------------------------------------------------------
    // Role Management (Admin)
    // -------------------------------------------------------------------------

    /**
     * @notice Authorizes a university faculty or registrar address to issue credentials.
     * @param issuer Address to grant issuer privileges.
     */
    function addIssuer(address issuer) public {
        require(msg.sender == admin, "Only admin can add issuer");
        authorizedIssuers[issuer] = true;
        emit IssuerAdded(issuer, msg.sender);
    }

    /**
     * @notice Removes issuer privileges from an address.
     * @param issuer Address to revoke issuer privileges from.
     */
    function removeIssuer(address issuer) public {
        require(msg.sender == admin, "Only admin can remove issuer");
        authorizedIssuers[issuer] = false;
        emit IssuerRemoved(issuer, msg.sender);
    }

    /**
     * @notice Transfers administrative control to a new university admin address.
     * @param newAdmin Address of the new administrator.
     */
    function transferAdmin(address newAdmin) public {
        require(msg.sender == admin, "Only admin can transfer role");
        address previousAdmin = admin;
        admin = newAdmin;
        emit AdminTransferred(previousAdmin, newAdmin);
    }

    // -------------------------------------------------------------------------
    // Credential Lifecycle Functions
    // -------------------------------------------------------------------------

    /**
     * @notice Issues a new academic credential record.
     * @param credentialId Unique identifier for the credential.
     * @param dataHash Cryptographic hash of off-chain degree & graduate commitment.
     * @param ipfsCid IPFS Content Identifier pointing to off-chain credential metadata.
     * @param expiresAt Optional expiration timestamp (0 means non-expiring degree).
     */
    function issueCredential(
        bytes32 credentialId,
        bytes32 dataHash,
        string memory ipfsCid,
        uint64 expiresAt
    ) public {
        require(authorizedIssuers[msg.sender], "Only authorized issuer");
        require(
            credentials[credentialId].status == CredentialStatus.None,
            "Credential already exists"
        );

        credentials[credentialId] = Credential({
            dataHash: dataHash,
            ipfsCid: ipfsCid,
            issuer: msg.sender,
            issuedAt: uint64(block.timestamp),
            expiresAt: expiresAt,
            revokedAt: 0,
            status: CredentialStatus.Active,
            statusReason: ""
        });

        totalCredentials += 1;
        issuerCredentialCount[msg.sender] += 1;

        emit CredentialIssued(credentialId, msg.sender, dataHash, ipfsCid, expiresAt);
    }

    /**
     * @notice Temporarily suspends an active credential (e.g., pending academic review).
     * @param credentialId Identifier of the credential to suspend.
     * @param reason Non-PII administrative reason for suspension.
     */
    function suspendCredential(bytes32 credentialId, string memory reason) public {
        Credential storage cred = credentials[credentialId];
        require(cred.status == CredentialStatus.Active, "Credential is not active");
        require(
            msg.sender == cred.issuer || msg.sender == admin,
            "Not issuer or admin"
        );

        cred.status = CredentialStatus.Suspended;
        cred.statusReason = reason;

        emit CredentialSuspended(credentialId, msg.sender, reason);
    }

    /**
     * @notice Reinstates a suspended credential back to Active status (Admin only).
     * @param credentialId Identifier of the suspended credential.
     */
    function reinstateCredential(bytes32 credentialId) public {
        require(msg.sender == admin, "Only admin can reinstate");
        Credential storage cred = credentials[credentialId];
        require(cred.status == CredentialStatus.Suspended, "Credential is not suspended");

        cred.status = CredentialStatus.Active;
        cred.statusReason = "";

        emit CredentialReinstated(credentialId, msg.sender);
    }

    /**
     * @notice Permanently withdraws a credential (irreversible).
     * @param credentialId Identifier of the credential to revoke.
     * @param reason Non-PII administrative reason for revocation.
     */
    function revokeCredential(bytes32 credentialId, string memory reason) public {
        Credential storage cred = credentials[credentialId];
        require(
            cred.status == CredentialStatus.Active ||
                cred.status == CredentialStatus.Suspended,
            "Credential cannot be revoked"
        );
        require(
            msg.sender == cred.issuer || msg.sender == admin,
            "Not issuer or admin"
        );

        cred.status = CredentialStatus.Revoked;
        cred.revokedAt = uint64(block.timestamp);
        cred.statusReason = reason;

        emit CredentialRevoked(credentialId, msg.sender, reason);
    }

    /**
     * @notice Updates an expired credential's stored status to Expired.
     * @param credentialId Identifier of the credential past its expiration time.
     */
    function markExpired(bytes32 credentialId) public {
        Credential storage cred = credentials[credentialId];
        require(cred.status == CredentialStatus.Active, "Credential is not active");
        require(
            cred.expiresAt != 0 && block.timestamp >= cred.expiresAt,
            "Credential has not expired"
        );

        cred.status = CredentialStatus.Expired;
        cred.statusReason = "Expired";

        emit CredentialExpired(credentialId);
    }

    // -------------------------------------------------------------------------
    // Public Verification & Read Functions
    // -------------------------------------------------------------------------

    /**
     * @notice Verifies whether a credential is valid and matches an off-chain data hash.
     * @param credentialId Identifier of the credential to verify.
     * @param expectedDataHash Expected keccak256 hash computed from off-chain proof.
     * @return isValid True if active, not expired, and hash matches.
     * @return effectiveStatus Current status (returns Expired if past expiresAt).
     * @return issuer Address of the issuing authority.
     * @return issuedAt Timestamp when credential was issued.
     * @return expiresAt Expiration timestamp (0 if non-expiring).
     */
    function verifyCredential(bytes32 credentialId, bytes32 expectedDataHash)
        public
        view
        returns (
            bool isValid,
            CredentialStatus effectiveStatus,
            address issuer,
            uint64 issuedAt,
            uint64 expiresAt
        )
    {
        Credential memory cred = credentials[credentialId];
        effectiveStatus = cred.status;

        if (
            effectiveStatus == CredentialStatus.Active &&
            cred.expiresAt != 0 &&
            block.timestamp >= cred.expiresAt
        ) {
            effectiveStatus = CredentialStatus.Expired;
        }

        isValid =
            effectiveStatus == CredentialStatus.Active &&
            cred.dataHash == expectedDataHash;

        return (isValid, effectiveStatus, cred.issuer, cred.issuedAt, cred.expiresAt);
    }

    /**
     * @notice Retrieves the stored metadata for a given credential ID.
     * @param credentialId Identifier of the credential.
     * @return dataHash Hash commitment of the off-chain credential data.
     * @return ipfsCid IPFS CID of the off-chain credential document.
     * @return issuer Address of the issuing authority.
     * @return issuedAt Issuance timestamp.
     * @return expiresAt Expiration timestamp (0 if none).
     * @return revokedAt Revocation timestamp (0 if not revoked).
     * @return status Stored lifecycle status.
     * @return statusReason Non-PII reason string if suspended/revoked/expired.
     */
    function getCredential(bytes32 credentialId)
        public
        view
        returns (
            bytes32 dataHash,
            string memory ipfsCid,
            address issuer,
            uint64 issuedAt,
            uint64 expiresAt,
            uint64 revokedAt,
            CredentialStatus status,
            string memory statusReason
        )
    {
        Credential memory cred = credentials[credentialId];
        return (
            cred.dataHash,
            cred.ipfsCid,
            cred.issuer,
            cred.issuedAt,
            cred.expiresAt,
            cred.revokedAt,
            cred.status,
            cred.statusReason
        );
    }
}
