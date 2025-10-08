// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {MEVTreasury} from "./MEVTreasury.sol";

/// @notice Minimal interfaces to interact with the hook for type imports
interface IEireneHookLike {
    function minTradeVolume() external view returns (uint256);
}

/// @title BlockManager
/// @notice Maintains cumulative normalized volume (CNV), emits block candidates,
/// and finalizes blocks when relayers atomically capture and deposit MEV.
contract BlockManager {
    struct Header {
        uint256 height;
        bytes32 prevHash;
        bytes32 merkleRoot;
        uint256 cnv; // snapshot at finalize
        uint256 timestamp;
        address relayer;
        bytes32 cid; // offchain payload root/CID (e.g. IPFS CID hash)
        uint256 mevRealized; // amount deposited to treasury in finalize tx
    }

    event BlockCandidate(uint256 indexed nextHeight, uint256 cnv);
    event BlockFinalized(
        uint256 indexed height,
        bytes32 headerHash,
        bytes32 merkleRoot,
        uint256 cnv,
        address relayer,
        uint256 mevRealized
    );
    event TradeRecorded(bytes32 indexed poolId, uint256 normalizedVolume, bytes32 payloadCid, uint256 newCnv);

    MEVTreasury public immutable treasury;
    uint256 public immutable volumePerBlock; // VPB

    uint256 public cumulativeNormalizedVolume; // CNV
    uint256 public height; // last finalized height
    bytes32 public lastHeaderHash; // hash of last header

    mapping(uint256 => Header) public headers; // height => header

    constructor(MEVTreasury _treasury, uint256 _volumePerBlock) {
        require(address(_treasury) != address(0), "TREASURY_ZERO");
        require(_volumePerBlock > 0, "VPB_ZERO");
        treasury = _treasury;
        volumePerBlock = _volumePerBlock;
    }

    // -----------------------
    // Trade accounting path
    // -----------------------

    function recordTrade(bytes32 poolId, uint256 normalizedVolume, bytes32 payloadCid) external {
        require(normalizedVolume > 0, "VOL_ZERO");
        cumulativeNormalizedVolume += normalizedVolume;
        emit TradeRecorded(poolId, normalizedVolume, payloadCid, cumulativeNormalizedVolume);

        uint256 nextHeight = height + 1;
        if (cumulativeNormalizedVolume >= nextHeight * volumePerBlock) {
            emit BlockCandidate(nextHeight, cumulativeNormalizedVolume);
        }
    }

    // -----------------------
    // Finalization path
    // -----------------------

    function finalizeBlock(
        bytes32 merkleRoot,
        bytes32 cid,
        uint256 cnvSnapshot,
        uint256 mevRealized
    ) external payable {
        // Atomic MEV capture: require that ETH sent equals mevRealized and is forwarded to treasury
        require(msg.value == mevRealized, "MEV_MISMATCH");
        require(cnvSnapshot <= cumulativeNormalizedVolume, "CNV_FUTURE");

        // forward ETH to treasury atomically
        (bool ok, ) = address(treasury).call{value: mevRealized}("");
        require(ok, "TREASURY_DEPOSIT_FAIL");

        uint256 newHeight = height + 1;
        require(cnvSnapshot >= newHeight * volumePerBlock, "THRESHOLD_NOT_MET");

        Header memory h = Header({
            height: newHeight,
            prevHash: lastHeaderHash,
            merkleRoot: merkleRoot,
            cnv: cnvSnapshot,
            timestamp: block.timestamp,
            relayer: msg.sender,
            cid: cid,
            mevRealized: mevRealized
        });
        bytes32 hHash = keccak256(abi.encode(h));

        headers[newHeight] = h;
        height = newHeight;
        lastHeaderHash = hHash;

        emit BlockFinalized(newHeight, hHash, merkleRoot, cnvSnapshot, msg.sender, mevRealized);
    }
}


