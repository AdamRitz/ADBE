import "./DBE/G2Operation.sol";

contract CRSVerifierStrict {
    // 密码学定义区
    bool test = false;
    uint256 constant PRIME_Q =
        21888242871839275222246405745257275088696311157297823662689037894645226208583;
    uint256 public times = 0;
    // 结构体区
    struct G1Point {
        uint256 x;
        uint256 y;
    }
    struct PK {
        G1Point pkg1;
        G2Operation.G2Point[] pkg2;
    }

    // 生成元区
    G1Point g1 = G1Point(1, 2);
    G1Point g1neg =
        G1Point(
            1,
            21888242871839275222246405745257275088696311157297823662689037894645226208581
        );
    G2Operation.G2Point g2 =
        G2Operation.G2Point(
            10857046999023057135944570762232829481370756359578518086990519993285655852781,
            11559732032986387107991004021392285783925812861821192530917403151452391805634,
            8495653923123431417604973247489272438418190587263600148770280649306958101930,
            4082367875863433681332203403145435568316851327593401208105741076214120093531
        );
    // PP 区
    G1Point[] public ppg1s;
    G2Operation.G2Point[] public ppg2s;
    mapping(address => bytes32) public userHash;
    mapping(address => PK) public userPK;
    uint256 L;
    // 函数区
    function GetPK() public view returns (PK memory ){
        return userPK[msg.sender];
    }
    function Join(PK calldata upk,uint256 j) public returns (uint256) {
        // Round1
        G1Point[2] memory tempg1;
        G2Operation.G2Point[2] memory tempg2;
        tempg1[0] = negate(upk.pkg1);
        tempg2[0] = ppg2s[L];

        for (uint256 i = 1; i <=L; i++) {
            if(i==L+1-j){
                continue;
            }
            tempg1[1] = ppg1s[L-i];
            tempg2[1] = upk.pkg2[i];
            if (!pairing(tempg1, tempg2)) {
                return i;
            }
        }
        userPK[msg.sender]=upk;
        return 0;
    }
    function GetPP(
        uint256 L
    ) public view returns (G1Point[] memory, G2Operation.G2Point[] memory) {
        return (ppg1s, ppg2s);
    }
    function initPP(uint256 LL) public {
        L = LL;
        delete ppg1s;
        delete ppg2s;
        ppg1s.push(G1Point(0, 0));
        ppg2s.push(G2Operation.G2Point(0, 0, 0, 0));
        for (uint256 i = 0; i < L; i++) {
            ppg1s.push(G1Point(0, 0));
        }
        for (uint256 i = 0; i < 2 * L; i++) {
            ppg2s.push(G2Operation.G2Point(0, 0, 0, 0));
        }
        ppg1s[0]=g1;
        ppg2s[0]=g2;
    }

    function add1(
        G1Point memory p1,
        G1Point memory p2
    ) internal view returns (G1Point memory r) {
        uint256[4] memory input = [p1.x, p1.y, p2.x, p2.y];
        assembly {
            if iszero(staticcall(gas(), 0x06, input, 0x80, r, 0x40)) {
                revert(0, 0)
            }
        }
    }
    function AddPP(
        G1Point[] calldata g1s,
        G2Operation.G2Point[] calldata g2s
    ) public returns (bool) {
        uint256 L = g1s.length - 1;
        for (uint256 i = 1; i <= L; i++) {
            ppg1s[i] = add1(ppg1s[i], g1s[i]);
        }
        for (uint256 i = 1; i <= 2 * L; i++) {
            ppg2s[i] = G2Operation.add(ppg2s[i], g2s[i]);
        }
        return true;
    }
    function negate(G1Point memory p) internal pure returns (G1Point memory) {
        if (p.x == 0 && p.y == 0) return p;
        return G1Point(p.x, PRIME_Q - (p.y % PRIME_Q));
    }

    function pairing(
        G1Point[2] memory p1,
        G2Operation.G2Point[2] memory p2
    ) public view returns (bool) {
        require(p1.length == p2.length, "len mismatch");

        uint256[12] memory input;

        // i = 0
        input[0] = p1[0].x;
        input[1] = p1[0].y;
        input[2] = p2[0].x2;
        input[3] = p2[0].x1;
        input[4] = p2[0].y2;
        input[5] = p2[0].y1;

        // i = 1
        input[6] = p1[1].x;
        input[7] = p1[1].y;
        input[8] = p2[1].x2;
        input[9] = p2[1].x1;
        input[10] = p2[1].y2;
        input[11] = p2[1].y1;

        uint256[1] memory out;
        bool success;
        assembly {
            success := staticcall(gas(), 8, input, 0x180, out, 0x20)
        }
        return success && out[0] == 1;
    }

    function debugWhichFails(
        G1Point[] calldata g1s,
        G2Operation.G2Point[] calldata g2s
    ) public returns (uint256) {
        require(userHash[msg.sender] == hashG1G2_encode(g1s, g2s));
        times = times + 1;
        uint256 L = g1s.length - 1;
        require(g2s.length == 2 * L + 1, "g2s length wrong");

        G1Point[2] memory p1;
        G2Operation.G2Point[2] memory p2;

        // Round1: return 1000+j if fail
        p1[1] = negate(g1);
        p2[0] = g2;
        for (uint256 j = 1; j <= L; j++) {
            p1[0] = g1s[j];
            p2[1] = g2s[j];
            if (!pairing(p1, p2)) return 1000 + j;
        }
        times = times + 1;
        // Round2: return 2000+j if fail
        p1[0] = g1s[1];
        p1[1] = negate(g1);
        for (uint256 j = 1; j <= 2 * L - 1; j++) {
            if (j == L || j == L + 1) continue;
            p2[0] = g2s[j];
            p2[1] = g2s[j + 1];
            if (!pairing(p1, p2)) return 2000 + j;
        }
        times = times + 1;
        // Round3
        p1[0] = g1s[2];
        p1[1] = negate(g1);
        p2[0] = g2s[L];
        p2[1] = g2s[L + 2];
        if (!pairing(p1, p2)) return 3000;
        times = times + 1;
        return 0;
    }

    function verifyStrict(
        G1Point[] calldata g1s,
        G2Operation.G2Point[] calldata g2s
    ) public returns (bool) {
        uint256 L = g1s.length - 1;
        G1Point[2] memory tempG1s;
        G2Operation.G2Point[2] memory tempG2s;

        require(g2s.length == 2 * L + 1, "g2s length wrong");
        require(userHash[msg.sender] == hashG1G2_encode(g1s, g2s), "wrong");
        /* =========================
           Round 1
           e(g1s[j], g2) = e(g1, g2s[j])
           ========================= */
        tempG1s[1] = negate(g1);
        tempG2s[0] = g2;
        for (uint256 j = 1; j <= L; j++) {
            tempG1s[0] = g1s[j];
            tempG2s[1] = g2s[j];
            if (!pairing(tempG1s, tempG2s)) {
                return false;
            }
        }

        /* =========================
           Round 2 
           e(g1s[1], g2s[j]) = e(g1, g2s[j+1])
           ========================= */
        tempG1s[0] = g1s[1];
        tempG1s[1] = negate(g1);

        for (uint256 j = 1; j <= 2 * L - 1; j++) {
            if (j == L || j == L + 1) continue;
            tempG2s[0] = g2s[j];
            tempG2s[1] = g2s[j + 1];
            if (!pairing(tempG1s, tempG2s)) {
                return false;
            }
        }

        /* =========================
           Round 3 
           缺失项检查
           ========================= */
        tempG1s[0] = g1s[2];
        tempG1s[1] = negate(g1);
        tempG2s[0] = g2s[L];
        tempG2s[1] = g2s[L + 2];
        if (!pairing(tempG1s, tempG2s)) {
            return false;
        }

        return true;
    }

    function submitCRS(bytes32 a) public {
        userHash[msg.sender] = a;
    }
    function hashG1G2_encodeM(
        G1Point[] calldata g1s,
        G2Operation.G2Point[] calldata g2s
    ) public returns (bytes32) {
        return keccak256(abi.encode(g1s, g2s));
    }
    function hashG1G2_encode(
        G1Point[] calldata g1s,
        G2Operation.G2Point[] calldata g2s
    ) public view returns (bytes32) {
        return keccak256(abi.encode(g1s, g2s));
    }
}
