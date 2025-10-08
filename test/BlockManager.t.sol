// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Test} from "forge-std/Test.sol";

import {MEVTreasury} from "../src/MEVTreasury.sol";
import {BlockManager} from "../src/BlockManager.sol";

contract BlockManagerTest is Test {
    MEVTreasury treasury;
    BlockManager bm;

    uint256 constant VPB = 100;

    function setUp() public {
        treasury = new MEVTreasury();
        bm = new BlockManager(treasury, VPB);
    }

    function test_RecordTradeEmitsCandidateAtThreshold() public {
        bytes32 pool = bytes32(uint256(1));
        vm.expectEmit(true, false, false, true);
        emit BlockManager.BlockCandidate(1, VPB);

        bm.recordTrade(pool, VPB, bytes32(0));
        assertEq(bm.cumulativeNormalizedVolume(), VPB);
    }

    function test_FinalizeBlock_TransfersETHAndStoresHeader() public {
        // Reach threshold for height 1
        bytes32 pool = bytes32(uint256(1));
        bm.recordTrade(pool, VPB + 10, bytes32(0));

        uint256 mev = 1 ether;
        uint256 prevTreasury = address(treasury).balance;

        BlockManager.Header memory beforeHeader;
        // finalize
        bytes32 root = keccak256("root");
        bytes32 cid = keccak256("cid");
        vm.expectEmit(true, false, false, false, address(bm));
        // We only check indexed height and data fields that we set; headerHash is derived
        emit BlockManager.BlockFinalized(1, bytes32(0), root, VPB + 10, address(this), mev);

        bm.finalizeBlock{value: mev}(root, cid, VPB + 10, mev);

        // Treasury received ETH
        assertEq(address(treasury).balance, prevTreasury + mev);

        // Header stored
        (uint256 height,, bytes32 mr, uint256 cnv,, address relayer, bytes32 storedCid, uint256 mevRealized) = bm.headers(1);
        assertEq(height, 1);
        assertEq(mr, root);
        assertEq(cnv, VPB + 10);
        assertEq(relayer, address(this));
        assertEq(storedCid, cid);
        assertEq(mevRealized, mev);
        assertEq(bm.height(), 1);
    }
}


