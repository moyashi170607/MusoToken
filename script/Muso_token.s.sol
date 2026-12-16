// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {MusoToken} from "../src/Muso_token.sol";

/// @notice 無双トークン (MUSO) をデプロイする。
/// @dev 初期供給 100,000 MUSO は全額 holder に入る。
///      holder は環境変数 MUSO_HOLDER で指定でき、未指定ならデプロイした人になる。
contract MusoTokenScript is Script {
    function run() external returns (MusoToken token) {
        vm.startBroadcast();
        (, address deployer,) = vm.readCallers();
        address holder = vm.envOr("MUSO_HOLDER", deployer);

        token = new MusoToken(holder);
        vm.stopBroadcast();

        console.log("MusoToken:", address(token));
        console.log("holder   :", holder);
    }
}
