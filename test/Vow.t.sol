// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test, console2} from "forge-std/Test.sol";
import {Vow} from "../src/Vow.sol";

contract VowTest is Test {
    Vow public vow;

    address public alice = makeAddr("alice");
    address public bob = makeAddr("bob");
    address public charlie = makeAddr("charlie");
    address public treasury = makeAddr("treasury");

    uint256 constant STAKE = 0.1 ether;
    uint256 constant ONE_WEEK = 7 days;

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
    event ReputationMinted(address indexed account, bool kept, uint256 newTotal);

    function setUp() public {
        vow = new Vow(treasury);
        vm.deal(alice, 10 ether);
        vm.deal(bob, 10 ether);
    }

    /*//////////////////////////////////////////////////////////////
                            CREATE VOW TESTS
    //////////////////////////////////////////////////////////////*/

    function test_createVow() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship feature X", deadline, bob);

        assertEq(vowId, 0);
        assertEq(vow.vowCount(), 1);

        Vow.VowData memory v = vow.getVow(vowId);
        assertEq(v.creator, alice);
        assertEq(v.verifier, bob);
        assertEq(v.stake, STAKE);
        assertEq(v.deadline, deadline);
        assertEq(v.description, "Ship feature X");
        assertEq(uint8(v.state), uint8(Vow.VowState.Active));
    }

    function test_createVow_emitsEvent() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.expectEmit(true, true, true, true);
        emit VowCreated(0, alice, bob, STAKE, deadline, "Ship feature X");

        vm.prank(alice);
        vow.createVow{value: STAKE}("Ship feature X", deadline, bob);
    }

    function test_createVow_selfVerified() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Personal goal", deadline, alice);

        Vow.VowData memory v = vow.getVow(vowId);
        assertEq(v.verifier, alice);
    }

    function test_createVow_revert_deadlineInPast() public {
        vm.prank(alice);
        vm.expectRevert(Vow.InvalidDeadline.selector);
        vow.createVow{value: STAKE}("Too late", block.timestamp - 1, bob);
    }

    function test_createVow_revert_deadlineNow() public {
        vm.prank(alice);
        vm.expectRevert(Vow.InvalidDeadline.selector);
        vow.createVow{value: STAKE}("Exactly now", block.timestamp, bob);
    }

    function test_createVow_revert_zeroVerifier() public {
        vm.prank(alice);
        vm.expectRevert(Vow.InvalidVerifier.selector);
        vow.createVow{value: STAKE}("No verifier", block.timestamp + ONE_WEEK, address(0));
    }

    function test_createVow_revert_zeroStake() public {
        vm.prank(alice);
        vm.expectRevert(Vow.InvalidStake.selector);
        vow.createVow("No stake", block.timestamp + ONE_WEEK, bob);
    }

    /*//////////////////////////////////////////////////////////////
                          VERIFY COMPLETE TESTS
    //////////////////////////////////////////////////////////////*/

    function test_verifyComplete() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(bob);
        vow.verifyComplete(vowId);

        Vow.VowData memory v = vow.getVow(vowId);
        assertEq(uint8(v.state), uint8(Vow.VowState.Verified));
    }

    function test_verifyComplete_emitsEvent() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.expectEmit(true, true, false, false);
        emit VowVerified(vowId, bob);

        vm.prank(bob);
        vow.verifyComplete(vowId);
    }

    function test_verifyComplete_revert_notVerifier() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(charlie);
        vm.expectRevert(Vow.NotVerifier.selector);
        vow.verifyComplete(vowId);
    }

    function test_verifyComplete_revert_afterDeadline() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.warp(deadline + 1);

        vm.prank(bob);
        vm.expectRevert(Vow.DeadlinePassed.selector);
        vow.verifyComplete(vowId);
    }

    function test_verifyComplete_revert_alreadyVerified() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(bob);
        vow.verifyComplete(vowId);

        vm.prank(bob);
        vm.expectRevert(Vow.VowNotActive.selector);
        vow.verifyComplete(vowId);
    }

    /*//////////////////////////////////////////////////////////////
                          CLAIM COMPLETE TESTS
    //////////////////////////////////////////////////////////////*/

    function test_claimComplete() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(bob);
        vow.verifyComplete(vowId);

        uint256 balanceBefore = alice.balance;

        vm.prank(alice);
        vow.claimComplete(vowId);

        assertEq(alice.balance, balanceBefore + STAKE);
        assertEq(vow.keptVows(alice), 1);

        Vow.VowData memory v = vow.getVow(vowId);
        assertEq(uint8(v.state), uint8(Vow.VowState.Completed));
    }

    function test_claimComplete_emitsEvents() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(bob);
        vow.verifyComplete(vowId);

        vm.expectEmit(true, false, false, true);
        emit ReputationMinted(alice, true, 1);

        vm.expectEmit(true, true, false, true);
        emit VowCompleted(vowId, alice, STAKE);

        vm.prank(alice);
        vow.claimComplete(vowId);
    }

    function test_claimComplete_revert_notCreator() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(bob);
        vow.verifyComplete(vowId);

        vm.prank(bob);
        vm.expectRevert(Vow.NotCreator.selector);
        vow.claimComplete(vowId);
    }

    function test_claimComplete_revert_notVerified() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(alice);
        vm.expectRevert(Vow.VowNotVerified.selector);
        vow.claimComplete(vowId);
    }

    /*//////////////////////////////////////////////////////////////
                           MARK BROKEN TESTS
    //////////////////////////////////////////////////////////////*/

    function test_markBroken() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.warp(deadline + 1);

        vow.markBroken(vowId);

        assertEq(vow.brokenVows(alice), 1);

        Vow.VowData memory v = vow.getVow(vowId);
        assertEq(uint8(v.state), uint8(Vow.VowState.Broken));
    }

    function test_markBroken_emitsEvents() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.warp(deadline + 1);

        vm.expectEmit(true, false, false, true);
        emit ReputationMinted(alice, false, 1);

        vm.expectEmit(true, true, false, false);
        emit VowBroken(vowId, alice);

        vow.markBroken(vowId);
    }

    function test_markBroken_revert_deadlineNotPassed() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.expectRevert(Vow.DeadlineNotPassed.selector);
        vow.markBroken(vowId);
    }

    function test_markBroken_revert_alreadyVerified() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.prank(bob);
        vow.verifyComplete(vowId);

        vm.warp(deadline + 1);

        vm.expectRevert(Vow.VowNotActive.selector);
        vow.markBroken(vowId);
    }

    function test_canMarkBroken() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        assertFalse(vow.canMarkBroken(vowId));

        vm.warp(deadline + 1);

        assertTrue(vow.canMarkBroken(vowId));
    }

    /*//////////////////////////////////////////////////////////////
                          CLAIM BROKEN TESTS
    //////////////////////////////////////////////////////////////*/

    function test_claimBroken_toTreasury() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.warp(deadline + 1);
        vow.markBroken(vowId);

        uint256 treasuryBefore = treasury.balance;

        vow.claimBroken(vowId);

        assertEq(treasury.balance, treasuryBefore + STAKE);

        Vow.VowData memory v = vow.getVow(vowId);
        assertEq(uint8(v.state), uint8(Vow.VowState.Claimed));
    }

    function test_claimBroken_toVerifierWhenNoTreasury() public {
        // Deploy with no treasury
        Vow vowNoTreasury = new Vow(address(0));
        vm.deal(alice, 10 ether);

        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vowNoTreasury.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.warp(deadline + 1);
        vowNoTreasury.markBroken(vowId);

        uint256 bobBefore = bob.balance;

        vowNoTreasury.claimBroken(vowId);

        assertEq(bob.balance, bobBefore + STAKE);
    }

    function test_claimBroken_revert_notBroken() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.expectRevert(Vow.VowNotBroken.selector);
        vow.claimBroken(vowId);
    }

    function test_claimBroken_revert_alreadyClaimed() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: STAKE}("Ship it", deadline, bob);

        vm.warp(deadline + 1);
        vow.markBroken(vowId);
        vow.claimBroken(vowId);

        vm.expectRevert(Vow.VowNotBroken.selector);
        vow.claimBroken(vowId);
    }

    /*//////////////////////////////////////////////////////////////
                          REPUTATION TESTS
    //////////////////////////////////////////////////////////////*/

    function test_reputationScore() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        // Create and complete 3 vows
        for (uint i = 0; i < 3; i++) {
            vm.prank(alice);
            uint256 vowId = vow.createVow{value: STAKE}("Vow", deadline, bob);

            vm.prank(bob);
            vow.verifyComplete(vowId);

            vm.prank(alice);
            vow.claimComplete(vowId);
        }

        assertEq(vow.keptVows(alice), 3);
        assertEq(vow.reputationScore(alice), 3);

        // Create and break 1 vow
        vm.prank(alice);
        uint256 brokenVowId = vow.createVow{value: STAKE}("Will break", deadline, bob);

        vm.warp(deadline + 1);
        vow.markBroken(brokenVowId);

        assertEq(vow.brokenVows(alice), 1);
        assertEq(vow.reputationScore(alice), 2); // 3 - 1
    }

    function test_reputationScore_minimumZero() public {
        uint256 deadline = block.timestamp + ONE_WEEK;

        // Create and break 2 vows
        for (uint i = 0; i < 2; i++) {
            vm.prank(alice);
            uint256 vowId = vow.createVow{value: STAKE}("Will break", deadline, bob);

            vm.warp(deadline + 1);
            vow.markBroken(vowId);

            deadline = block.timestamp + ONE_WEEK;
        }

        assertEq(vow.keptVows(alice), 0);
        assertEq(vow.brokenVows(alice), 2);
        assertEq(vow.reputationScore(alice), 0); // Max(0-2, 0) = 0
    }

    /*//////////////////////////////////////////////////////////////
                            FUZZ TESTS
    //////////////////////////////////////////////////////////////*/

    function testFuzz_createVow(uint256 stake, uint256 deadline) public {
        stake = bound(stake, 1, 100 ether);
        deadline = bound(deadline, block.timestamp + 1, block.timestamp + 365 days);

        vm.deal(alice, stake);

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: stake}("Fuzz vow", deadline, bob);

        Vow.VowData memory v = vow.getVow(vowId);
        assertEq(v.stake, stake);
        assertEq(v.deadline, deadline);
    }

    function testFuzz_fullLifecycle(uint256 stake, uint256 duration) public {
        stake = bound(stake, 0.001 ether, 10 ether);
        duration = bound(duration, 1 hours, 30 days);

        uint256 deadline = block.timestamp + duration;

        vm.deal(alice, stake);

        vm.prank(alice);
        uint256 vowId = vow.createVow{value: stake}("Lifecycle test", deadline, bob);

        // Verify before deadline
        vm.warp(block.timestamp + duration / 2);

        vm.prank(bob);
        vow.verifyComplete(vowId);

        // Claim
        uint256 balanceBefore = alice.balance;

        vm.prank(alice);
        vow.claimComplete(vowId);

        assertEq(alice.balance, balanceBefore + stake);
        assertEq(vow.keptVows(alice), 1);
    }
}
