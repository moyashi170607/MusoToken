// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {MusoToken} from "../src/Muso_token.sol";
import {MusoTokenScript} from "../script/Muso_token.s.sol";

contract MusoTokenTest is Test {
    bytes32 constant PERMIT_TYPEHASH =
        keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)");

    MusoToken token;
    uint256 supply;

    address holder = makeAddr("holder");
    address alice = makeAddr("alice");
    address bob = makeAddr("bob");

    function setUp() public {
        token = new MusoToken(holder);
        supply = token.INIT_SUPPLY();
    }

    // ---------------------------------------------------------------
    // 基本情報
    // ---------------------------------------------------------------

    function test_Metadata() public view {
        assertEq(token.name(), unicode"無双トークン");
        assertEq(token.symbol(), "MUSO");
        assertEq(token.decimals(), 18);
    }

    function test_InitialSupplyGoesToHolder() public view {
        assertEq(token.totalSupply(), 100_000e18);
        assertEq(token.balanceOf(holder), supply);
    }

    // ---------------------------------------------------------------
    // 送金
    // ---------------------------------------------------------------

    function test_Transfer() public {
        vm.prank(holder);
        token.transfer(alice, 100e18);

        assertEq(token.balanceOf(alice), 100e18);
        assertEq(token.balanceOf(holder), supply - 100e18);
    }

    function testFuzz_TransferKeepsTotalSupply(uint256 amount) public {
        amount = bound(amount, 0, supply);

        vm.prank(holder);
        token.transfer(alice, amount);

        assertEq(token.balanceOf(alice), amount);
        assertEq(token.balanceOf(holder) + token.balanceOf(alice), supply);
        assertEq(token.totalSupply(), supply);
    }

    function test_RevertWhen_TransferExceedsBalance() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, 0, 1));
        vm.prank(alice);
        token.transfer(bob, 1);
    }

    function test_TransferFromWithApproval() public {
        vm.prank(holder);
        token.approve(alice, 50e18);

        vm.prank(alice);
        token.transferFrom(holder, bob, 30e18);

        assertEq(token.balanceOf(bob), 30e18);
        assertEq(token.allowance(holder, alice), 20e18);
    }

    function test_RevertWhen_TransferFromWithoutApproval() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, alice, 0, 1));
        vm.prank(alice);
        token.transferFrom(holder, bob, 1);
    }

    // ---------------------------------------------------------------
    // バーン
    // ---------------------------------------------------------------

    function test_Burn() public {
        vm.prank(holder);
        token.burn(1_000e18);

        assertEq(token.balanceOf(holder), supply - 1_000e18);
        assertEq(token.totalSupply(), supply - 1_000e18);
    }

    function test_BurnFromNeedsApproval() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientAllowance.selector, alice, 0, 1e18));
        vm.prank(alice);
        token.burnFrom(holder, 1e18);

        vm.prank(holder);
        token.approve(alice, 1e18);
        vm.prank(alice);
        token.burnFrom(holder, 1e18);

        assertEq(token.totalSupply(), supply - 1e18);
    }

    // ---------------------------------------------------------------
    // Permit (署名だけで approve する)
    // ---------------------------------------------------------------

    function test_Permit() public {
        (address owner, uint256 ownerKey) = makeAddrAndKey("owner");
        uint256 deadline = block.timestamp + 1 hours;
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(ownerKey, owner, alice, 10e18, 0, deadline);

        // 署名さえあれば誰が送ってもよい (ガス代は送った人が払う)
        vm.prank(bob);
        token.permit(owner, alice, 10e18, deadline, v, r, s);

        assertEq(token.allowance(owner, alice), 10e18);
        assertEq(token.nonces(owner), 1);
    }

    function test_RevertWhen_PermitReplayed() public {
        (address owner, uint256 ownerKey) = makeAddrAndKey("owner");
        uint256 deadline = block.timestamp + 1 hours;
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(ownerKey, owner, alice, 10e18, 0, deadline);
        token.permit(owner, alice, 10e18, deadline, v, r, s);

        // 同じ署名を使い回すと nonce がずれて別の署名者として復元される
        vm.expectPartialRevert(ERC20Permit.ERC2612InvalidSigner.selector);
        token.permit(owner, alice, 10e18, deadline, v, r, s);
    }

    function test_RevertWhen_PermitExpired() public {
        (address owner, uint256 ownerKey) = makeAddrAndKey("owner");
        uint256 deadline = vm.getBlockTimestamp() + 1 hours;
        (uint8 v, bytes32 r, bytes32 s) = _signPermit(ownerKey, owner, alice, 10e18, 0, deadline);

        vm.warp(deadline + 1);
        vm.expectRevert(abi.encodeWithSelector(ERC20Permit.ERC2612ExpiredSignature.selector, deadline));
        token.permit(owner, alice, 10e18, deadline, v, r, s);
    }

    // ---------------------------------------------------------------
    // 投票力 (ERC20Votes)
    // ---------------------------------------------------------------

    function test_VotesAreZeroUntilDelegated() public {
        assertEq(token.getVotes(holder), 0);

        vm.prank(holder);
        token.delegate(holder);

        assertEq(token.getVotes(holder), supply);
    }

    function test_DelegateToSomeoneElse() public {
        vm.prank(holder);
        token.delegate(alice);

        assertEq(token.getVotes(alice), supply);
        assertEq(token.getVotes(holder), 0);
        assertEq(token.balanceOf(alice), 0); // 投票力だけ移り、トークンは移らない
    }

    function test_TransferMovesVotes() public {
        vm.prank(holder);
        token.delegate(holder);
        vm.prank(alice);
        token.delegate(alice);

        vm.prank(holder);
        token.transfer(alice, 400e18);

        assertEq(token.getVotes(holder), supply - 400e18);
        assertEq(token.getVotes(alice), 400e18);
    }

    /// 投票コントラクトで「投票開始時点の残高」を使うための仕組み。
    /// 投票後にトークンを他人へ送っても、過去の投票力は変わらない。
    function test_PastVotesAreSnapshotted() public {
        vm.prank(holder);
        token.delegate(holder);
        uint256 snapshot = vm.getBlockNumber();

        vm.roll(vm.getBlockNumber() + 1);
        vm.prank(holder);
        token.transfer(alice, 500e18);
        vm.roll(vm.getBlockNumber() + 1);

        assertEq(token.getPastVotes(holder, snapshot), supply);
        assertEq(token.getVotes(holder), supply - 500e18);
    }

    // ---------------------------------------------------------------
    // デプロイスクリプト
    // ---------------------------------------------------------------

    function test_DeployScriptSendsSupplyToMusoHolder() public {
        vm.setEnv("MUSO_HOLDER", vm.toString(alice));

        MusoToken deployed = new MusoTokenScript().run();

        assertEq(deployed.totalSupply(), 100_000e18);
        assertEq(deployed.balanceOf(alice), 100_000e18);
    }

    // ---------------------------------------------------------------
    // helpers
    // ---------------------------------------------------------------

    function _signPermit(uint256 key, address owner, address spender, uint256 value, uint256 nonce, uint256 deadline)
        internal
        view
        returns (uint8 v, bytes32 r, bytes32 s)
    {
        bytes32 structHash = keccak256(abi.encode(PERMIT_TYPEHASH, owner, spender, value, nonce, deadline));
        bytes32 digest = keccak256(abi.encodePacked("\x19\x01", token.DOMAIN_SEPARATOR(), structHash));
        return vm.sign(key, digest);
    }
}
