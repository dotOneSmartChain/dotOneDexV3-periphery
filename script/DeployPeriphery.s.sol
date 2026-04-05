// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";

contract DeployPeriphery is Script {
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address factoryAddress = vm.envAddress("FACTORY_ADDRESS");
        

        address wethAddress = vm.envOr("WETH_ADDRESS", address(0));

        vm.startBroadcast(deployerPrivateKey);


        // 3. Deploy NonfungiblePositionManager
        // Constructor args: (address _factory, address _WETH9, address _tokenDescriptor_)
        // We use address(0) for the descriptor to skip the complex SVG generation logic for now
        address npm = deployCode(
            "NonfungiblePositionManager.sol:NonfungiblePositionManager",
            abi.encode(factoryAddress, wethAddress, address(0))
        );
        console.log("Deployed PositionManager at:", npm);

        // 4. Deploy SwapRouter
        // Constructor args: (address _factory, address _WETH9)
        address router = deployCode(
            "SwapRouter.sol:SwapRouter",
            abi.encode(factoryAddress, wethAddress)
        );
        console.log("Deployed SwapRouter at:", router);

        // 5. Deploy Quoter
        // Constructor args: (address _factory, address _WETH9)
        address quoter = deployCode(
            "Quoter.sol:Quoter",
            abi.encode(factoryAddress, wethAddress)
        );
        console.log("Deployed Quoter at:", quoter);

        vm.stopBroadcast();
    }
}