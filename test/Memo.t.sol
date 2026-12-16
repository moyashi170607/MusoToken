// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {Vm} from "forge-std/Vm.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {MusoToken} from "../src/Muso_token.sol";

contract MemoTest is Test {
    bytes32 constant ORDER_42 = keccak256("order:42");
    bytes32 constant ORDER_43 = keccak256("order:43");

    MusoToken token;
    address holder = makeAddr("holder");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() public {
        token = new MusoToken(holder);
    }

    // ---------------------------------------------------------------
    // 基本
    // ---------------------------------------------------------------

    function test_TransferWithMemo() public {
        vm.expectEmit(address(token));
        emit IERC20.Transfer(holder, alice, 5e18);
        vm.expectEmit(address(token));
        emit MusoToken.Memo(holder, alice, 5e18, ORDER_42, unicode"ランチ代");

        vm.prank(holder);
        assertTrue(token.transferWithMemo(alice, 5e18, ORDER_42, unicode"ランチ代"));
        assertEq(token.balanceOf(alice), 5e18);
        assertEq(token.balanceOf(holder), token.INIT_SUPPLY() - 5e18);
    }

    /// ref を使わないときはゼロ、メモは空でも送れる
    function test_TransferWithMemoWithoutRefAndMemo() public {
        vm.expectEmit(address(token));
        emit MusoToken.Memo(holder, alice, 1e18, bytes32(0), "");

        vm.prank(holder);
        token.transferWithMemo(alice, 1e18, bytes32(0), "");
        assertEq(token.balanceOf(alice), 1e18);
    }

    function test_TransferWithMemoMovesVotes() public {
        vm.prank(alice);
        token.delegate(alice);
        vm.prank(holder);
        token.transferWithMemo(alice, 5e18, ORDER_42, "x");
        assertEq(token.getVotes(alice), 5e18);
    }

    function testFuzz_TransferWithMemo(uint256 amount, bytes32 ref, string memory memo) public {
        amount = bound(amount, 0, token.INIT_SUPPLY());

        vm.expectEmit(address(token));
        emit MusoToken.Memo(holder, alice, amount, ref, memo);

        vm.prank(holder);
        token.transferWithMemo(alice, amount, ref, memo);
        assertEq(token.balanceOf(alice), amount);
        assertEq(token.totalSupply(), token.INIT_SUPPLY());
    }

    // ---------------------------------------------------------------
    // ログの形 (cast logs などチェーン外のツールが頼りにする部分)
    // ---------------------------------------------------------------

    /// チェーン外のツールは、このシグネチャのハッシュ (topics[0]) で Memo を探す。
    /// 引数の型や順番を変えると値が変わり、既存の検索方法が使えなくなる。
    function test_MemoEventSignature() public pure {
        assertEq(MusoToken.Memo.selector, keccak256("Memo(address,address,uint256,bytes32,string)"));
    }

    /// from, to, ref は topics (検索できる欄)、value と memo は data に入る
    function test_MemoLogLayout() public {
        vm.recordLogs();
        vm.prank(holder);
        token.transferWithMemo(alice, 5e18, ORDER_42, unicode"ランチ代");

        Vm.Log[] memory logs = vm.getRecordedLogs();
        assertEq(logs.length, 2);

        // 先に通常の Transfer、その後に Memo
        assertEq(logs[0].topics[0], IERC20.Transfer.selector);

        Vm.Log memory memoLog = logs[1];
        assertEq(memoLog.emitter, address(token));
        assertEq(memoLog.topics.length, 4);
        assertEq(memoLog.topics[0], MusoToken.Memo.selector);
        assertEq(memoLog.topics[1], bytes32(uint256(uint160(holder))));
        assertEq(memoLog.topics[2], bytes32(uint256(uint160(alice))));
        assertEq(memoLog.topics[3], ORDER_42);

        (uint256 value, string memory memo) = abi.decode(memoLog.data, (uint256, string));
        assertEq(value, 5e18);
        assertEq(memo, unicode"ランチ代");
    }

    /// 同じ ref は何度でも使える (二重払いはコントラクトでは防がない)。
    /// 返金にも同じ ref を使えば、その注文に関する送金を ref だけで追える。
    function test_RefCanBeReusedAndFiltered() public {
        vm.recordLogs();
        vm.prank(holder);
        token.transferWithMemo(alice, 5e18, ORDER_42, unicode"支払い");
        vm.prank(holder);
        token.transferWithMemo(bob, 1e18, ORDER_43, unicode"別の注文");
        vm.prank(alice);
        token.transferWithMemo(holder, 5e18, ORDER_42, unicode"返金");

        Vm.Log[] memory logs = vm.getRecordedLogs();
        Vm.Log[] memory hits = _memosWithRef(logs, ORDER_42);

        assertEq(hits.length, 2);
        assertEq(hits[0].topics[1], bytes32(uint256(uint160(holder)))); // 支払い: holder -> alice
        assertEq(hits[0].topics[2], bytes32(uint256(uint160(alice))));
        assertEq(hits[1].topics[1], bytes32(uint256(uint160(alice)))); // 返金: alice -> holder
        assertEq(hits[1].topics[2], bytes32(uint256(uint160(holder))));

        assertEq(token.balanceOf(alice), 0);
        assertEq(token.balanceOf(holder), token.INIT_SUPPLY() - 1e18);
    }

    // ---------------------------------------------------------------
    // 失敗するケース
    // ---------------------------------------------------------------

    function test_RevertWhen_TransferWithMemoExceedsBalance() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, 0, 1));
        vm.prank(alice);
        token.transferWithMemo(holder, 1, ORDER_42, "x");
    }

    function test_RevertWhen_TransferWithMemoToZeroAddress() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InvalidReceiver.selector, address(0)));
        vm.prank(holder);
        token.transferWithMemo(address(0), 1, ORDER_42, "x");
    }

    // ---------------------------------------------------------------
    // helpers
    // ---------------------------------------------------------------

    /// `cast logs ... "" "" <ref>` と同じく、指定した ref の Memo だけを取り出す
    function _memosWithRef(Vm.Log[] memory logs, bytes32 ref) internal view returns (Vm.Log[] memory hits) {
        uint256 n;
        for (uint256 i; i < logs.length; i++) {
            if (_isMemoWithRef(logs[i], ref)) n++;
        }
        hits = new Vm.Log[](n);
        n = 0;
        for (uint256 i; i < logs.length; i++) {
            if (_isMemoWithRef(logs[i], ref)) hits[n++] = logs[i];
        }
    }

    function _isMemoWithRef(Vm.Log memory log, bytes32 ref) internal view returns (bool) {
        return log.emitter == address(token) && log.topics.length == 4 && log.topics[0] == MusoToken.Memo.selector
            && log.topics[3] == ref;
    }
}
