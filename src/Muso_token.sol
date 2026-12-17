// SPDX-License-Identifier: MIT

pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {ERC20Burnable} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {ERC20Votes} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Votes.sol";
import {Nonces} from "@openzeppelin/contracts/utils/Nonces.sol";

contract MusoToken is ERC20, ERC20Burnable, ERC20Permit, ERC20Votes {
    uint256 public constant INIT_SUPPLY = 100_000e18;

    string public constant GENESIS_MESSAGE = "The Labs 17/Dec/2026 Students on brink of second Q&A wipeout by MUSO";

    /// @notice メモ付き送金のときだけ、通常の Transfer イベントに加えて出る
    event Memo(address indexed from, address indexed to, uint256 value, bytes32 indexed ref, string memo);

    constructor(address holder) ERC20(unicode"無双トークン", "MUSO") ERC20Permit(unicode"無双トークン") {
        _mint(holder, INIT_SUPPLY);
    }

    /// @notice メモ付きで送金する (例: "ランチ代", "order:42")
    /// @dev メモはチェーン上に永久に公開される
    function transferWithMemo(address to, uint256 value, bytes32 ref, string calldata memo) external returns (bool) {
        _transfer(msg.sender, to, value);
        emit Memo(msg.sender, to, value, ref, memo);
        return true;
    }

    function decimals() public pure override returns (uint8) {
        return 18;
    }

    function _update(address from, address to, uint256 value) internal override(ERC20, ERC20Votes) {
        super._update(from, to, value);
    }

    function nonces(address owner) public view override(ERC20Permit, Nonces) returns (uint256) {
        return super.nonces(owner);
    }
}
