// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title Vow Protocol
 * @author Dragon Bot Z 🐉
 * @notice Make public, stake-backed commitments with on-chain reputation tracking
 * @dev Soulbound reputation tokens minted on vow completion/failure
 */
contract Vow is ReentrancyGuard {
    /*//////////////////////////////////////////////////////////////
                                 TYPES
    //////////////////////////////////////////////////////////////*/

    enum VowState {
        Active,      // Vow is live, deadline not passed
        Verified,    // Verifier confirmed completion
        Completed,   // Creator claimed stake back
        Broken,      // Deadline passed without verification
        Claimed      // Broken vow stake claimed
    }

    struct VowData {
        address creator;
        address verifier;
        uint256 stake;
        uint256 deadline;
        string description;
        VowState state;
    }

    /*//////////////////////////////////////////////////////////////
                                 STORAGE
    //////////////////////////////////////////////////////////////*/

    mapping(uint256 => VowData) public vows;
    uint256 public vowCount;

    // Soulbound reputation tracking
    mapping(address => uint256) public keptVows;
    mapping(address => uint256) public brokenVows;

    // Beneficiary for broken vow stakes (0 = verifier gets it)
    address public immutable treasury;

    /*//////////////////////////////////////////////////////////////
                                 EVENTS
    //////////////////////////////////////////////////////////////*/

    event VowCreated(
        uint256 indexed vowId,
        address indexed creator,
        address indexed verifier,
        uint256 stake,
        uint256 deadline,
        string description
    );

    event VowVerified(uint256 indexed vowId, address indexed verifier);
    event VowCompleted(uint256 indexed vowId, address indexed creator, uint256 stakeReturned);
    event VowBroken(uint256 indexed vowId, address indexed creator);
    event BrokenVowClaimed(uint256 indexed vowId, address indexed claimant, uint256 amount);

    // Soulbound reputation events (ERC-5192 style)
    event Locked(address indexed account, uint256 tokenType); // tokenType: 0=kept, 1=broken
    event ReputationMinted(address indexed account, bool kept, uint256 newTotal);

    /*//////////////////////////////////////////////////////////////
                                 ERRORS
    //////////////////////////////////////////////////////////////*/

    error InvalidDeadline();
    error InvalidVerifier();
    error InvalidStake();
    error NotVerifier();
    error NotCreator();
    error VowNotActive();
    error VowNotVerified();
    error VowNotBroken();
    error DeadlineNotPassed();
    error DeadlinePassed();
    error AlreadyClaimed();

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @param _treasury Address to receive broken vow stakes (0 = verifier gets it)
     */
    constructor(address _treasury) {
        treasury = _treasury;
    }

    /*//////////////////////////////////////////////////////////////
                            CORE FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Create a new vow with stake
     * @param description What you're committing to
     * @param deadline Unix timestamp by which the vow must be verified
     * @param verifier Address that can verify completion (can be creator for self-verified)
     * @return vowId The ID of the created vow
     */
    function createVow(
        string calldata description,
        uint256 deadline,
        address verifier
    ) external payable returns (uint256 vowId) {
        if (deadline <= block.timestamp) revert InvalidDeadline();
        if (verifier == address(0)) revert InvalidVerifier();
        if (msg.value == 0) revert InvalidStake();

        vowId = vowCount++;

        vows[vowId] = VowData({
            creator: msg.sender,
            verifier: verifier,
            stake: msg.value,
            deadline: deadline,
            description: description,
            state: VowState.Active
        });

        emit VowCreated(vowId, msg.sender, verifier, msg.value, deadline, description);
    }

    /**
     * @notice Verifier confirms the vow has been fulfilled
     * @param vowId The vow to verify
     */
    function verifyComplete(uint256 vowId) external {
        VowData storage vow = vows[vowId];

        if (msg.sender != vow.verifier) revert NotVerifier();
        if (vow.state != VowState.Active) revert VowNotActive();
        if (block.timestamp > vow.deadline) revert DeadlinePassed();

        vow.state = VowState.Verified;

        emit VowVerified(vowId, msg.sender);
    }

    /**
     * @notice Creator claims stake back after verification
     * @param vowId The vow to claim
     */
    function claimComplete(uint256 vowId) external nonReentrant {
        VowData storage vow = vows[vowId];

        if (msg.sender != vow.creator) revert NotCreator();
        if (vow.state != VowState.Verified) revert VowNotVerified();

        vow.state = VowState.Completed;

        // Mint soulbound "kept" reputation
        keptVows[vow.creator]++;
        emit ReputationMinted(vow.creator, true, keptVows[vow.creator]);
        emit Locked(vow.creator, 0);

        uint256 stake = vow.stake;
        emit VowCompleted(vowId, vow.creator, stake);

        (bool success,) = vow.creator.call{value: stake}("");
        require(success, "Transfer failed");
    }

    /**
     * @notice Mark a vow as broken after deadline passes without verification
     * @param vowId The vow to mark as broken
     */
    function markBroken(uint256 vowId) external {
        VowData storage vow = vows[vowId];

        if (vow.state != VowState.Active) revert VowNotActive();
        if (block.timestamp <= vow.deadline) revert DeadlineNotPassed();

        vow.state = VowState.Broken;

        // Mint soulbound "broken" reputation
        brokenVows[vow.creator]++;
        emit ReputationMinted(vow.creator, false, brokenVows[vow.creator]);
        emit Locked(vow.creator, 1);

        emit VowBroken(vowId, vow.creator);
    }

    /**
     * @notice Claim the stake from a broken vow
     * @param vowId The broken vow to claim from
     */
    function claimBroken(uint256 vowId) external nonReentrant {
        VowData storage vow = vows[vowId];

        if (vow.state != VowState.Broken) revert VowNotBroken();

        vow.state = VowState.Claimed;

        uint256 stake = vow.stake;
        address recipient = treasury != address(0) ? treasury : vow.verifier;

        emit BrokenVowClaimed(vowId, recipient, stake);

        (bool success,) = recipient.call{value: stake}("");
        require(success, "Transfer failed");
    }

    /*//////////////////////////////////////////////////////////////
                             VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Get full vow details
     */
    function getVow(uint256 vowId) external view returns (VowData memory) {
        return vows[vowId];
    }

    /**
     * @notice Calculate reputation score (kept - broken, minimum 0)
     */
    function reputationScore(address account) external view returns (uint256) {
        uint256 kept = keptVows[account];
        uint256 broken = brokenVows[account];
        return kept > broken ? kept - broken : 0;
    }

    /**
     * @notice Check if a vow can be marked as broken
     */
    function canMarkBroken(uint256 vowId) external view returns (bool) {
        VowData storage vow = vows[vowId];
        return vow.state == VowState.Active && block.timestamp > vow.deadline;
    }
}
