// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";

// ==========================================
// 1. Minimal Mocks
// ==========================================


contract MockERC20 {
    string public name = "Mock";
    string public symbol = "MCK";
    uint8 public decimals = 18;
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) public { 
        balanceOf[to] += amount; 
    }
    
    function approve(address spender, uint256 amount) public returns (bool) {
        allowance[msg.sender][spender] = amount; 
        return true;
    }

    function transfer(address to, uint256 amount) public returns (bool) {
        require(balanceOf[msg.sender] >= amount, "Insufficient balance");
        balanceOf[msg.sender] -= amount;
        balanceOf[to] += amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) public returns (bool) {
        require(allowance[from][msg.sender] >= amount, "Allowance exceeded");
        require(balanceOf[from] >= amount, "Insufficient balance");
        
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

contract MockWETH is MockERC20 {
    function deposit() external payable { balanceOf[msg.sender] += msg.value; }
    function withdraw(uint256 amount) external { balanceOf[msg.sender] -= amount; }
}

// ==========================================
// 2. Periphery Interfaces (0.8.x Compatible)
// ==========================================
interface INonfungiblePositionManager {
    struct MintParams {
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }
    function createAndInitializePoolIfNecessary(address token0, address token1, uint24 fee, uint160 sqrtPriceX96) external payable returns (address pool);
    function mint(MintParams calldata params) external payable returns (uint256 tokenId, uint128 liquidity, uint256 amount0, uint256 amount1);
}

interface ISwapRouter {
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 deadline;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }
    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}

// ==========================================
// 3. The Test Contract
// ==========================================
contract PeripheryTest is Test {
    address factory;
    MockWETH weth;
    INonfungiblePositionManager npm;
    ISwapRouter router;

    MockERC20 token0;
    MockERC20 token1;

    function sortTokens(address a, address b) internal pure returns (address, address) {
        return a < b ? (a, b) : (b, a);
    }

    function setUp() public {

        // Add this at the bottom of setUp()
        bytes memory poolBytecode = vm.getCode("DotOneSwapV3Pool.sol:DotOneSwapV3Pool");
        console.log("--- YOUR POOL INIT CODE HASH ---");
        console.logBytes32(keccak256(poolBytecode));

        // 1. Deploy Tokens
        MockERC20 tA = new MockERC20();
        MockERC20 tB = new MockERC20();
        (address t0, address t1) = sortTokens(address(tA), address(tB));
        token0 = MockERC20(t0);
        token1 = MockERC20(t1);

        weth = new MockWETH();

        // 2. Deploy Factory (from your lib/ folder)
        factory = deployCode("DotOneSwapV3Factory.sol:DotOneSwapV3Factory");

        // 3. Deploy NPM
        // args: factory, weth, tokenDescriptor (address(0) is fine for testing)
        address npmAddr = deployCode(
            "NonfungiblePositionManager.sol:NonfungiblePositionManager", 
            abi.encode(factory, address(weth), address(0))
        );
        npm = INonfungiblePositionManager(npmAddr);

        // 4. Deploy Router
        // args: factory, weth
        address routerAddr = deployCode(
            "SwapRouter.sol:SwapRouter", 
            abi.encode(factory, address(weth))
        );
        router = ISwapRouter(routerAddr);
    }

    function test_MintAndSwapViaPeriphery() public {
        uint256 amount = 1000 ether;

        // Give ourselves tokens
        token0.mint(address(this), amount);
        token1.mint(address(this), amount);

        // ==========================================
        // ACTION 1: Initialize Pool & Add Liquidity
        // ==========================================
        
        // The NPM handles creating the pool AND initializing it in one step!
        // 79228162514264337593543950336 = 1:1 price
        npm.createAndInitializePoolIfNecessary(
            address(token0), 
            address(token1), 
            3000, 
            79228162514264337593543950336
        );

        // Approve NPM to take our tokens
        token0.approve(address(npm), amount);
        token1.approve(address(npm), amount);

        // Setup Mint Parameters
        INonfungiblePositionManager.MintParams memory mintParams = INonfungiblePositionManager.MintParams({
            token0: address(token0),
            token1: address(token1),
            fee: 3000,
            tickLower: -60000, // Wide range for testing
            tickUpper: 60000,
            amount0Desired: 100 ether,
            amount1Desired: 100 ether,
            amount0Min: 0, // Slippage protection (0 for tests)
            amount1Min: 0,
            recipient: address(this),
            deadline: block.timestamp + 100
        });

        // Add liquidity and receive the NFT (tokenId)
        (uint256 tokenId, , , ) = npm.mint(mintParams);
        console.log("Liquidity NFT Minted! Token ID:", tokenId);

        // ==========================================
        // ACTION 2: Swap Tokens
        // ==========================================
        
        // We want to swap 10 Token0 for some Token1
        uint256 swapAmount = 10 ether;
        token0.approve(address(router), swapAmount);

        ISwapRouter.ExactInputSingleParams memory swapParams = ISwapRouter.ExactInputSingleParams({
            tokenIn: address(token0),
            tokenOut: address(token1),
            fee: 3000,
            recipient: address(this),
            deadline: block.timestamp + 100,
            amountIn: swapAmount,
            amountOutMinimum: 0, // In production, calculate this!
            sqrtPriceLimitX96: 0 // 0 means no limit
        });

        uint256 balanceToken1Before = token1.balanceOf(address(this));
        
        // Execute the Swap
        uint256 amountOut = router.exactInputSingle(swapParams);
        
        uint256 balanceToken1After = token1.balanceOf(address(this));

        console.log("Swap Executed!");
        console.log("Token1 Received:", amountOut);
        
        // Verify we actually got tokens back
        assertGt(amountOut, 0, "Swap yielded 0 tokens");
        assertEq(balanceToken1After - balanceToken1Before, amountOut, "Balance did not increase correctly");
    }
}