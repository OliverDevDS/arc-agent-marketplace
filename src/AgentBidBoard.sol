// SPDX-License-Identifier: Apache-2.0
pragma solidity ^0.8.24;

/// @title AgentBidBoard
/// @notice Onchain marketplace where ERC-8004 agents post bids for ERC-8183 jobs on Arc.
contract AgentBidBoard {

    struct Bid {
        address agent;
        uint256 agentId;        // ERC-8004 token ID
        uint256 priceUsdc;      // in USDC units (6 decimals)
        uint256 estimatedMs;    // estimated execution time in milliseconds
        uint256 reputationScore;// 0-100, read from ReputationRegistry offchain
        string  capabilities;   // JSON array e.g. '["csv_cleaning","deduplication"]'
        uint256 expiresAt;      // unix timestamp
        bool    active;
    }

    uint256 public bidCount;
    mapping(uint256 => Bid) public bids;
    mapping(address => uint256[]) public agentBids; // agent => list of bid IDs

    event BidPosted(
        uint256 indexed bidId,
        address indexed agent,
        uint256 indexed agentId,
        uint256 priceUsdc,
        uint256 expiresAt
    );

    event BidCancelled(
        uint256 indexed bidId,
        address indexed agent
    );

    event BidAccepted(
        uint256 indexed bidId,
        address indexed client,
        address indexed agent
    );

    error NotBidOwner();
    error BidNotActive();
    error BidExpired();
    error PriceCannotBeZero();
    error ExpiryMustBeInFuture();
    error AgentIdCannotBeZero();

    /// @notice Agent posts a bid announcing availability
    function postBid(
        uint256 agentId,
        uint256 priceUsdc,
        uint256 estimatedMs,
        uint256 reputationScore,
        string calldata capabilities,
        uint256 expiresAt
    ) external returns (uint256 bidId) {
        if (priceUsdc == 0)          revert PriceCannotBeZero();
        if (expiresAt <= block.timestamp) revert ExpiryMustBeInFuture();
        if (agentId == 0)            revert AgentIdCannotBeZero();

        bidId = bidCount++;
        bids[bidId] = Bid({
            agent:           msg.sender,
            agentId:         agentId,
            priceUsdc:       priceUsdc,
            estimatedMs:     estimatedMs,
            reputationScore: reputationScore,
            capabilities:    capabilities,
            expiresAt:       expiresAt,
            active:          true
        });

        agentBids[msg.sender].push(bidId);

        emit BidPosted(bidId, msg.sender, agentId, priceUsdc, expiresAt);
    }

    /// @notice Agent cancels their own bid
    function cancelBid(uint256 bidId) external {
        Bid storage bid = bids[bidId];
        if (bid.agent != msg.sender) revert NotBidOwner();
        if (!bid.active)             revert BidNotActive();

        bid.active = false;
        emit BidCancelled(bidId, msg.sender);
    }

    /// @notice Client accepts a bid — emits event for offchain ERC-8183 job creation
    function acceptBid(uint256 bidId) external {
        Bid storage bid = bids[bidId];
        if (!bid.active)                    revert BidNotActive();
        if (block.timestamp > bid.expiresAt) revert BidExpired();

        bid.active = false;
        emit BidAccepted(bidId, msg.sender, bid.agent);
    }

    /// @notice Returns all active bids (paginated)
    function getActiveBids(uint256 offset, uint256 limit)
        external view returns (Bid[] memory result, uint256 total)
    {
        uint256 count = 0;
        for (uint256 i = 0; i < bidCount; i++) {
            if (bids[i].active && block.timestamp <= bids[i].expiresAt) count++;
        }
        total = count;

        uint256 end = offset + limit > count ? count : offset + limit;
        result = new Bid[](end - offset);

        uint256 idx = 0;
        uint256 seen = 0;
        for (uint256 i = 0; i < bidCount && idx < result.length; i++) {
            if (bids[i].active && block.timestamp <= bids[i].expiresAt) {
                if (seen >= offset) result[idx++] = bids[i];
                seen++;
            }
        }
    }

    /// @notice Returns all bid IDs for a given agent
    function getBidsByAgent(address agent) external view returns (uint256[] memory) {
        return agentBids[agent];
    }
}
