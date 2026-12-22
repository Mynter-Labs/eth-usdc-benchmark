// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {TransientStateLibrary} from "@uniswap/v4-core/src/libraries/TransientStateLibrary.sol";
import {
    IPoolManager,
    Currency,
    SwapParams,
    PoolKey,
    ModifyLiquidityParams,
    IHooks
} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {console} from "forge-std/Test.sol";

interface IERC20 {
    function approve(address spender, uint256 value) external;

    function transferFrom(address from, address to, uint256 value) external;
    function decimals() external returns (uint8);
}

contract MinimalRouter {
    using TransientStateLibrary for IPoolManager;

    address gasToken = 0xC02aaA39b223FE8D0A0e5C4F27eAD9083C756Cc2;

    address immutable PM;

    constructor(address pm) {
        PM = pm;
    }

    function execute(PoolKey calldata key, SwapParams calldata params) external payable returns (int256 a0, int256 a1) {
        bytes memory callData = abi.encode(uint8(1), key, params);
        bytes memory data = IPoolManager(PM).unlock(callData);
        (a0, a1) = abi.decode(data, (int256, int256));
    }

    function executeWithHookData(PoolKey calldata key, SwapParams calldata params, bytes calldata hookData)
        external
        payable
        returns (int256 a0, int256 a1)
    {
        bytes memory callData = abi.encode(uint8(3), key, params, hookData);
        bytes memory data = IPoolManager(PM).unlock(callData);
        (a0, a1) = abi.decode(data, (int256, int256));
    }

    function addLiquidity(PoolKey calldata key, ModifyLiquidityParams calldata params) external payable {
        bytes memory callData = abi.encode(uint8(2), key, params);
        IPoolManager(PM).unlock(callData);
    }

    function unlockCallback(bytes calldata callData) external returns (bytes memory) {
        Currency currency1;
        Currency currency0;
        int256 amount0Delta;
        int256 amount1Delta;

        uint8 path;
        assembly {
            path := calldataload(0x44)
        }

        if (path == 2) {
            (, PoolKey memory key, ModifyLiquidityParams memory p) =
                abi.decode(callData, (uint8, PoolKey, ModifyLiquidityParams));

            currency0 = key.currency0;
            currency1 = key.currency1;

            IPoolManager(PM).modifyLiquidity(key, p, bytes(""));
            amount0Delta = IPoolManager(PM).currencyDelta(address(this), currency0);
            amount1Delta = IPoolManager(PM).currencyDelta(address(this), currency1);

            if (amount0Delta < 0) {
                if (currency0.isAddressZero()) {
                    IPoolManager(PM).settle{value: uint256(-amount0Delta)}();
                } else {
                    IPoolManager(PM).sync(currency0);
                    IERC20(Currency.unwrap(currency0)).transferFrom(tx.origin, PM, uint256(-amount0Delta));
                    IPoolManager(PM).settle();
                }
            }
            if (amount1Delta < 0) {
                IPoolManager(PM).sync(currency1);
                IERC20(Currency.unwrap(currency1)).transferFrom(tx.origin, PM, uint256(-amount1Delta));
                IPoolManager(PM).settle();
            }
        } else if (path == 1 || path == 3) {
            PoolKey memory key;
            SwapParams memory params;
            bytes memory hookData;
            if (path == 3) {
                (, key, params, hookData) = abi.decode(callData, (uint8, PoolKey, SwapParams, bytes));
            } else {
                (, key, params) = abi.decode(callData, (uint8, PoolKey, SwapParams));
            }

            currency0 = key.currency0;
            currency1 = key.currency1;

            IPoolManager(PM).swap(key, params, hookData);

            amount0Delta = IPoolManager(PM).currencyDelta(address(this), currency0);
            amount1Delta = IPoolManager(PM).currencyDelta(address(this), currency1);

            console.log("RouterDelta0", amount0Delta);
            console.log("RouterDelta1", amount1Delta);
            int256 hookAmount0Delta = IPoolManager(PM).currencyDelta(address(key.hooks), currency0);
            int256 hookAmount1Delta = IPoolManager(PM).currencyDelta(address(key.hooks), currency1);
            int256 hookWethDelta = IPoolManager(PM).currencyDelta(address(key.hooks), Currency.wrap(gasToken));
            int256 bridgeTokenDelta = IPoolManager(PM)
                .currencyDelta(address(key.hooks), Currency.wrap(0xdAC17F958D2ee523a2206206994597C13D831ec7));

            console.log("HookDelta0", hookAmount0Delta);
            console.log("HookDelta1", hookAmount1Delta);
            console.log("hookGasTokenDelta", hookWethDelta);
            console.log("hookBridgeTokenDelta", bridgeTokenDelta);

            if (amount0Delta > 0) {
                IPoolManager(PM).take(currency0, tx.origin, uint256(amount0Delta));
            }
            if (amount1Delta > 0) {
                IPoolManager(PM).take(currency1, tx.origin, uint256(amount1Delta));
            }
            if (amount0Delta < 0) {
                if (currency0.isAddressZero()) {
                    IPoolManager(PM).settle{value: uint256(-amount0Delta)}();
                } else {
                    IPoolManager(PM).sync(currency0);
                    IERC20(Currency.unwrap(currency0)).transferFrom(tx.origin, PM, uint256(-amount0Delta));
                    IPoolManager(PM).settle();
                }
            }
            if (amount1Delta < 0) {
                IPoolManager(PM).sync(currency1);
                IERC20(Currency.unwrap(currency1)).transferFrom(tx.origin, PM, uint256(-amount1Delta));
                IPoolManager(PM).settle();
            }
        }

        if (address(this).balance > 0) {
            (bool success,) = payable(tx.origin).call{value: address(this).balance}("");
            if (!success) {
                revert();
            }
        }

        return abi.encode(amount0Delta, amount1Delta);
    }
}
