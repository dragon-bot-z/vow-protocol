// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {Vow} from "../src/Vow.sol";

contract DeployScript is Script {
    function run() public returns (Vow) {
        // Treasury address - set to zero for verifier-gets-stake mode
        // Or set a real address for a community treasury
        address treasury = address(0);

        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");

        vm.startBroadcast(deployerPrivateKey);

        Vow vow = new Vow(treasury);

        console.log("Vow deployed at:", address(vow));
        console.log("Treasury:", treasury);

        vm.stopBroadcast();

        return vow;
    }
}
