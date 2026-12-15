// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Errors} from "@openzeppelin/contracts/interfaces/draft-IERC6093.sol";
import {MusoToken} from "../src/Muso_token.sol";

contract MemoTest is Test {
    MusoToken token;
    address holder = makeAddr("holder");
    address alice = makeAddr("alice");

    function setUp() public {
        token = new MusoToken(holder);
    }

    function test_TransferWithMemo() public {
        vm.expectEmit(address(token));
        emit IERC20.Transfer(holder, alice, 5e18);
        vm.expectEmit(address(token));
        emit MusoToken.Memo(holder, alice, 5e18, unicode"ランチ代");

        vm.prank(holder);
        assertTrue(token.transferWithMemo(alice, 5e18, unicode"ランチ代"));
        assertEq(token.balanceOf(alice), 5e18);
    }

    function test_TransferWithMemoMovesVotes() public {
        vm.prank(alice);
        token.delegate(alice);
        vm.prank(holder);
        token.transferWithMemo(alice, 5e18, "x");
        assertEq(token.getVotes(alice), 5e18);
    }

    function test_RevertWhen_TransferWithMemoExceedsBalance() public {
        vm.expectRevert(abi.encodeWithSelector(IERC20Errors.ERC20InsufficientBalance.selector, alice, 0, 1));
        vm.prank(alice);
        token.transferWithMemo(holder, 1, "x");
    }
}
