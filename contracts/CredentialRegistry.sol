// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/**
 * @title CredentialRegistry
 * @notice Academic Credentials Registry for issuing, verifying, suspending,
 *         expiring, and revoking university degrees without storing plain-text PII.
 * @dev Core contract structure, data model, lifecycle functions, and events
 *      authored by Abdulaziz Haya Alharbi (4500005).
 *      Access control modifiers, strict input validation, custom errors, and
 *      privacy-preserving hash/CID enforcement authored by Abdulrhman Ali Alblowi (4503274).
 */
contract CredentialRegistry {
    // -------------------------------------------------------------------------
    // Custom Errors (Gas-efficient error handling - 4503274)
    // -------------------------------------------------------------------------

    error UnauthorizedAdmin(address caller);
    error UnauthorizedIssuer(address caller);
    error UnauthorizedActor(address caller);
    error ZeroAddress();
    error InvalidCredentialId();
    error InvalidDataHash();
    error InvalidIpfsCid();
    error InvalidExpiration(uint64 provided, uint256 currentTimestamp);
    error EmptyReason();
    error IssuerAlreadyAuthorized(address issuer);
    error IssuerNotAuthorized(address issuer);
    error CredentialAlreadyExists(bytes32 credentialId);
    error CredentialNotFound(bytes32 credentialId);
    error InvalidCredentialStatus(
        bytes32 credentialId,
        CredentialStatus current,
        CredentialStatus expected
    );
    error CredentialNotExpired(bytes32 credentialId, uint64 expiresAt);

    // -------------------------------------------------------------------------
    // Data Types & State Variables
    // -------------------------------------------------------------------------

    /// @notice Lifecycle states of an academic credential.
    enum CredentialStatus {
        None,
        Active,
        Suspended,
        Revoked,
        Expired
    }

    /// @notice On-chain record for a single academic credential (strictly no plain-text PII).
    struct Credential {
        bytes32 dataHash;
        string ipfsCid;
        address issuer;
        uint64 issuedAt;
        CredentialStatus status;
        uint64 expiresAt;
        uint64 revokedAt;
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
    // Access Control Modifiers (4503274)
    // -------------------------------------------------------------------------

    /// @notice Restricts function execution exclusively to the university admin.
    modifier onlyAdmin() {
        if (msg.sender != admin) revert UnauthorizedAdmin(msg.sender);
        _;
    }

    /// @notice Restricts function execution exclusively to accredited issuers.
    modifier onlyAuthorizedIssuer() {
        if (!authorizedIssuers[msg.sender]) revert UnauthorizedIssuer(msg.sender);
        _;
    }

    /// @notice Restricts function execution to the credential's original issuer or the admin.
    modifier onlyIssuerOrAdmin(bytes32 credentialId) {
        Credential storage cred = credentials[credentialId];
        if (cred.status == CredentialStatus.None) revert CredentialNotFound(credentialId);
        if (msg.sender != cred.issuer && msg.sender != admin) {
            revert UnauthorizedActor(msg.sender);
        }
        _;
    }

    /// @notice Ensures an address parameter is not the zero address.
    modifier validAddress(address account) {
        if (account == address(0)) revert ZeroAddress();
        _;
    }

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
    function addIssuer(address issuer) external onlyAdmin validAddress(issuer) {
        if (authorizedIssuers[issuer]) revert IssuerAlreadyAuthorized(issuer);

        authorizedIssuers[issuer] = true;
        emit IssuerAdded(issuer, msg.sender);
    }

    /**
     * @notice Removes issuer privileges from an address.
     * @param issuer Address to revoke issuer privileges from.
     */
    function removeIssuer(address issuer) external onlyAdmin validAddress(issuer) {
        if (!authorizedIssuers[issuer]) revert IssuerNotAuthorized(issuer);

        authorizedIssuers[issuer] = false;
        emit IssuerRemoved(issuer, msg.sender);
    }

    /**
     * @notice Transfers administrative control to a new university admin address.
     * @param newAdmin Address of the new administrator.
     */
    function transferAdmin(address newAdmin) external onlyAdmin validAddress(newAdmin) {
        address previousAdmin = admin;
        admin = newAdmin;
        emit AdminTransferred(previousAdmin, newAdmin);
    }

    // -------------------------------------------------------------------------
    // Credential Lifecycle Functions
    // -------------------------------------------------------------------------

    /**
     * @notice Issues a new privacy-preserving academic credential record.
     * @dev Stores only cryptographic commitment (dataHash) and off-chain IPFS CID; no plain-text PII.
     * @param credentialId Unique non-zero identifier for the credential.
     * @param dataHash Non-zero cryptographic hash of off-chain degree & graduate commitment.
     * @param ipfsCid Non-empty IPFS Content Identifier pointing to off-chain encrypted/hashed metadata.
     * @param expiresAt Optional future expiration timestamp (0 means non-expiring degree).
     */
    function issueCredential(
        bytes32 credentialId,
        bytes32 dataHash,
        string calldata ipfsCid,
        uint64 expiresAt
    ) external onlyAuthorizedIssuer {
        if (credentialId == bytes32(0)) revert InvalidCredentialId();
        if (dataHash == bytes32(0)) revert InvalidDataHash();
        if (bytes(ipfsCid).length == 0) revert InvalidIpfsCid();
        if (expiresAt != 0 && expiresAt <= block.timestamp) {
            revert InvalidExpiration(expiresAt, block.timestamp);
        }
       Credential storage cred = credentials[credentialId];
        if (cred.status != CredentialStatus.None) {
            revert CredentialAlreadyExists(credentialId);
        }

        cred.dataHash = dataHash;
        cred.ipfsCid = ipfsCid;
        cred.issuer = msg.sender;
        cred.issuedAt = uint64(block.timestamp);
        if (expiresAt != 0) {
            cred.expiresAt = expiresAt;
        }
        cred.status = CredentialStatus.Active;

        unchecked {
            ++totalCredentials;
            ++issuerCredentialCount[msg.sender];
        }

        emit CredentialIssued(credentialId, msg.sender, dataHash, ipfsCid, expiresAt);
    }

    /**
     * @notice Temporarily suspends an active credential (e.g., pending academic review).
     * @param credentialId Identifier of the credential to suspend.
     * @param reason Non-empty, non-PII administrative reason for suspension.
     */
    function suspendCredential(bytes32 credentialId, string calldata reason)
        external
        onlyIssuerOrAdmin(credentialId)
    {
        if (bytes(reason).length == 0) revert EmptyReason();

       Credential storage cred = credentials[credentialId];
        CredentialStatus currentStatus = cred.status;
        if (currentStatus != CredentialStatus.Active) {
            revert InvalidCredentialStatus(
                credentialId,
                currentStatus,
                CredentialStatus.Active
            );
        }

        cred.status = CredentialStatus.Suspended;
        cred.statusReason = reason;

        emit CredentialSuspended(credentialId, msg.sender, reason);
    }

    /**
     * @notice Reinstates a suspended credential back to Active status (Admin only).
     * @param credentialId Identifier of the suspended credential.
     */
    function reinstateCredential(bytes32 credentialId) external onlyAdmin {
       Credential storage cred = credentials[credentialId];
        CredentialStatus currentStatus = cred.status;
        if (currentStatus == CredentialStatus.None) revert CredentialNotFound(credentialId);
        if (currentStatus != CredentialStatus.Suspended) {
            revert InvalidCredentialStatus(
                credentialId,
                currentStatus,
                CredentialStatus.Suspended
            );
        }

        cred.status = CredentialStatus.Active;
        delete cred.statusReason;

        emit CredentialReinstated(credentialId, msg.sender);
    }

    /**
     * @notice Permanently withdraws a credential (irreversible).
     * @param credentialId Identifier of the credential to revoke.
     * @param reason Non-empty, non-PII administrative reason for revocation.
     */
    function revokeCredential(bytes32 credentialId, string calldata reason)
        external
        onlyIssuerOrAdmin(credentialId)
    {
        if (bytes(reason).length == 0) revert EmptyReason();

        Credential storage cred = credentials[credentialId];
        CredentialStatus currentStatus = cred.status;
        if (
            currentStatus != CredentialStatus.Active &&
            currentStatus != CredentialStatus.Suspended
        ) {
            revert InvalidCredentialStatus(
                credentialId,
                currentStatus,
                CredentialStatus.Active
            );
        }

        cred.status = CredentialStatus.Revoked;
        cred.revokedAt = uint64(block.timestamp);
        cred.statusReason = reason;

        emit CredentialRevoked(credentialId, msg.sender, reason);
    }

    /**
     * @notice Updates an expired credential's stored status to Expired.
     * @param credentialId Identifier of the credential past its expiration time.
     */
    function markExpired(bytes32 credentialId) external {
        Credential storage cred = credentials[credentialId];
        CredentialStatus currentStatus = cred.status;
        if (currentStatus == CredentialStatus.None) revert CredentialNotFound(credentialId);
        if (currentStatus != CredentialStatus.Active) {
            revert InvalidCredentialStatus(
                credentialId,
                currentStatus,
                CredentialStatus.Active
            );
        }
        uint64 expiresAt = cred.expiresAt;
        if (expiresAt == 0 || block.timestamp < expiresAt) {
            revert CredentialNotExpired(credentialId, expiresAt);
        }

        cred.status = CredentialStatus.Expired;
        cred.statusReason = "Expired";

        emit CredentialExpired(credentialId);
    }

    // -------------------------------------------------------------------------
    // Public Verification & Read Functions
    // -------------------------------------------------------------------------

    /**
     * @notice Verifies whether a credential is valid and matches an off-chain data hash.
     * @dev Enables zero-PII verification by comparing cryptographic hashes without revealing personal data.
     * @param credentialId Identifier of the credential to verify.
     * @param expectedDataHash Expected keccak256 hash computed from off-chain proof.
     * @return isValid True if active, not expired, and hash matches.
     * @return effectiveStatus Current status (returns Expired if past expiresAt).
     * @return issuer Address of the issuing authority.
     * @return issuedAt Timestamp when credential was issued.
     * @return expiresAt Expiration timestamp (0 if non-expiring).
     */
    function verifyCredential(bytes32 credentialId, bytes32 expectedDataHash)
        external
        view
        returns (
            bool isValid,
            CredentialStatus effectiveStatus,
            address issuer,
            uint64 issuedAt,
            uint64 expiresAt
        )
    {
        if (credentialId == bytes32(0)) revert InvalidCredentialId();
        if (expectedDataHash == bytes32(0)) revert InvalidDataHash();

        Credential storage cred = credentials[credentialId];
        effectiveStatus = cred.status;
        expiresAt = cred.expiresAt;

        if (
            effectiveStatus == CredentialStatus.Active &&
            expiresAt != 0 &&
            block.timestamp >= expiresAt
        ) {
            effectiveStatus = CredentialStatus.Expired;
        }

        isValid =
            effectiveStatus == CredentialStatus.Active &&
            cred.dataHash == expectedDataHash;

        return (isValid, effectiveStatus, cred.issuer, cred.issuedAt, expiresAt);
    }

    /**
     * @notice Retrieves the stored privacy-preserving metadata for a given credential ID.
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
        external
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
        if (credentialId == bytes32(0)) revert InvalidCredentialId();

        Credential storage cred = credentials[credentialId];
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
