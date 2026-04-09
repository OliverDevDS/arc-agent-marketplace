// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

import "forge-std/Test.sol";
import "../src/AgentBidBoard.sol";

contract AgentBidBoardTest is Test {
    AgentBidBoard public board;

    address agent1  = address(0x1111);
    address agent2  = address(0x2222);
    address client  = address(0x3333);

    uint256 agentId1 = 1625;
    uint256 agentId2 = 42;
    uint256 price    = 2_500_000; // 2.50 USDC
    uint256 expiry;

    function setUp() public {
        board  = new AgentBidBoard();
        expiry = block.timestamp + 3600;
    }

    // ── postBid ──────────────────────────────────────────────

    function testPostBid() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '["csv_cleaning"]', expiry);

        assertEq(bidId, 0);
        (address a, uint256 aid, uint256 p,,,, uint256 exp, bool active) = board.bids(0);
        assertEq(a,      agent1);
        assertEq(aid,    agentId1);
        assertEq(p,      price);
        assertEq(exp,    expiry);
        assertTrue(active);
    }

    function testPostBidZeroPrice() public {
        vm.prank(agent1);
        vm.expectRevert(AgentBidBoard.PriceCannotBeZero.selector);
        board.postBid(agentId1, 0, 3000, 92, '[]', expiry);
    }

    function testPostBidZeroAgentId() public {
        vm.prank(agent1);
        vm.expectRevert(AgentBidBoard.AgentIdCannotBeZero.selector);
        board.postBid(0, price, 3000, 92, '[]', expiry);
    }

    function testPostBidExpiryInPast() public {
        vm.prank(agent1);
        vm.expectRevert(AgentBidBoard.ExpiryMustBeInFuture.selector);
        board.postBid(agentId1, price, 3000, 92, '[]', block.timestamp - 1);
    }

    // ── cancelBid ────────────────────────────────────────────

    function testCancelBid() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(agent1);
        board.cancelBid(bidId);

        (,,,,,,,bool active) = board.bids(bidId);
        assertFalse(active);
    }

    function testCancelBidNotOwner() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(agent2);
        vm.expectRevert(AgentBidBoard.NotBidOwner.selector);
        board.cancelBid(bidId);
    }

    function testCancelBidAlreadyInactive() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(agent1);
        board.cancelBid(bidId);

        vm.prank(agent1);
        vm.expectRevert(AgentBidBoard.BidNotActive.selector);
        board.cancelBid(bidId);
    }

    // ── acceptBid ────────────────────────────────────────────

    function testAcceptBid() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(client);
        board.acceptBid(bidId);

        (,,,,,,,bool active) = board.bids(bidId);
        assertFalse(active);
    }

    function testAcceptBidExpired() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.warp(expiry + 1);

        vm.prank(client);
        vm.expectRevert(AgentBidBoard.BidExpired.selector);
        board.acceptBid(bidId);
    }

    function testAcceptBidAlreadyInactive() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(client);
        board.acceptBid(bidId);

        vm.prank(client);
        vm.expectRevert(AgentBidBoard.BidNotActive.selector);
        board.acceptBid(bidId);
    }

    // ── getActiveBids ─────────────────────────────────────────

    function testGetActiveBids() public {
        vm.prank(agent1);
        board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(agent2);
        board.postBid(agentId2, price, 5000, 75, '[]', expiry);

        (AgentBidBoard.Bid[] memory result, uint256 total) = board.getActiveBids(0, 10);
        assertEq(total,         2);
        assertEq(result.length, 2);
        assertEq(result[0].agent, agent1);
        assertEq(result[1].agent, agent2);
    }

    function testGetActiveBidsExcludesExpired() public {
        vm.prank(agent1);
        board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(agent2);
        board.postBid(agentId2, price, 5000, 75, '[]', block.timestamp + 10);

        vm.warp(block.timestamp + 11);

        (AgentBidBoard.Bid[] memory result, uint256 total) = board.getActiveBids(0, 10);
        assertEq(total,         1);
        assertEq(result.length, 1);
        assertEq(result[0].agent, agent1);
    }

    function testGetActiveBidsPagination() public {
        for (uint256 i = 0; i < 5; i++) {
            vm.prank(agent1);
            board.postBid(agentId1, price, 3000, 92, '[]', expiry);
        }

        (, uint256 total) = board.getActiveBids(0, 10);
        assertEq(total, 5);

        (AgentBidBoard.Bid[] memory page1,) = board.getActiveBids(0, 2);
        assertEq(page1.length, 2);

        (AgentBidBoard.Bid[] memory page2,) = board.getActiveBids(2, 2);
        assertEq(page2.length, 2);

        (AgentBidBoard.Bid[] memory page3,) = board.getActiveBids(4, 2);
        assertEq(page3.length, 1);
    }

    // ── getBidsByAgent ────────────────────────────────────────

    function testGetBidsByAgent() public {
        vm.prank(agent1);
        board.postBid(agentId1, price, 3000, 92, '[]', expiry);
        vm.prank(agent1);
        board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        uint256[] memory ids = board.getBidsByAgent(agent1);
        assertEq(ids.length, 2);
        assertEq(ids[0], 0);
        assertEq(ids[1], 1);
    }

    // ── events ────────────────────────────────────────────────

    function testBidPostedEvent() public {
        vm.prank(agent1);
        vm.expectEmit(true, true, true, true);
        emit AgentBidBoard.BidPosted(0, agent1, agentId1, price, expiry);
        board.postBid(agentId1, price, 3000, 92, '[]', expiry);
    }

    function testBidCancelledEvent() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(agent1);
        vm.expectEmit(true, true, false, false);
        emit AgentBidBoard.BidCancelled(bidId, agent1);
        board.cancelBid(bidId);
    }

    function testBidAcceptedEvent() public {
        vm.prank(agent1);
        uint256 bidId = board.postBid(agentId1, price, 3000, 92, '[]', expiry);

        vm.prank(client);
        vm.expectEmit(true, true, true, false);
        emit AgentBidBoard.BidAccepted(bidId, client, agent1);
        board.acceptBid(bidId);
    }
}
