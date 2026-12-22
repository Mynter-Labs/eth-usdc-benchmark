// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Test} from "forge-std/Test.sol";
import {MinimalRouter, Currency, SwapParams, PoolKey, IHooks} from "./MinimalRouter.sol";
import {IPoolManager} from "@uniswap/v4-core/src/interfaces/IPoolManager.sol";
import {PoolIdLibrary} from "@uniswap/v4-core/src/types/PoolId.sol";
import {StateLibrary} from "@uniswap/v4-core/src/libraries/StateLibrary.sol";
import {TickMath} from "@uniswap/v4-core/src/libraries/TickMath.sol";
import {FullMath} from "@uniswap/v4-core/src/libraries/FullMath.sol";
import {console} from "forge-std/console.sol";

interface IAggHook {
    function token0() external view returns (address);
    function token1() external view returns (address);
    function estimateTarget(bool zeroForOne, int256 amountSpecified) external view returns (uint160);
}

interface IERC20 {
    function approve(address spender, uint256 value) external returns (bool);
}

contract MainnetEthUsdcComparisonTest is Test {
    using PoolIdLibrary for PoolKey;
    using StateLibrary for IPoolManager;

    address internal constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address internal constant HOOK = 0x52bf1A8075581C2E40854D3ECe7181e1Fb41258B;
    address internal constant PM = 0x000000000004444c5dc75cB358380D2e3dE08A90;
    uint256 internal constant ETH_FUNDS = 100_000 ether;
    uint256 internal constant Q192 = 1 << 192;

    address internal user;
    MinimalRouter internal router;
    PoolKey internal hookKey;
    PoolKey internal standardKey;
    uint160 internal standardPrice;

    struct Result {
        bool reverted;
        bool quoteFailed;
        bool complete;
        uint256 filled;
        uint256 other;
        uint256 gasUsed;
        bytes reason;
    }

    function setUp() public {
        uint256 forkBlock = vm.envOr("LIVE_FORK_BLOCK", uint256(0));
        if (forkBlock == 0) vm.createSelectFork("eth");
        else vm.createSelectFork("eth", forkBlock);
        assertEq(block.chainid, 1, "Expected mainnet");
        assertGt(HOOK.code.length, 0, "Deployed hook has no code");
        assertEq(IAggHook(HOOK).token0(), address(0));
        assertEq(IAggHook(HOOK).token1(), USDC);

        hookKey = PoolKey(Currency.wrap(address(0)), Currency.wrap(USDC), 0, 1, IHooks(HOOK));
        standardKey = PoolKey(Currency.wrap(address(0)), Currency.wrap(USDC), 500, 10, IHooks(address(0)));
        (uint160 hookPrice,,,) = IPoolManager(PM).getSlot0(hookKey.toId());
        uint24 protocolFee;
        uint24 lpFee;
        (standardPrice,, protocolFee, lpFee) = IPoolManager(PM).getSlot0(standardKey.toId());
        assertGt(hookPrice, 0, "Hook pool is not initialized");
        assertGt(standardPrice, 0, "Standard pool is not initialized");
        assertGt(IPoolManager(PM).getLiquidity(standardKey.toId()), 0, "Standard pool has no active liquidity");

        user = makeAddr("mainnetComparisonUser");
        router = new MinimalRouter(PM);
        vm.deal(user, ETH_FUNDS);
        deal(USDC, user, 1_000_000_000e6);
        vm.prank(user);
        assertTrue(IERC20(USDC).approve(address(router), type(uint256).max));
        console.log("Mainnet fork block", block.number);
        console.log("Standard pool LP fee", uint256(lpFee));
        console.log("Standard pool protocol fee packed", uint256(protocolFee));
    }

    function testCompareDeployedHookAndStandardPool() public {
        uint256[6] memory ethAmounts = [uint256(0.01 ether), 0.1 ether, 1 ether, 5 ether, 10 ether, 100 ether];
        uint256[6] memory usdcAmounts = [uint256(10e6), 100e6, 1_000e6, 10_000e6, 100_000e6, 1_000_000e6];
        for (uint256 mode; mode < 4; ++mode) {
            bool zeroForOne = mode < 2;
            bool exactIn = mode % 2 == 0;
            for (uint256 i; i < ethAmounts.length; ++i) {
                uint256 amount = zeroForOne == exactIn ? ethAmounts[i] : usdcAmounts[i];
                _compare(mode, zeroForOne, exactIn, amount);
            }
        }
    }

    function _compare(uint256 mode, bool zeroForOne, bool exactIn, uint256 amount) private {
        uint256 snapshot = vm.snapshotState();
        Result memory hookResult = _swap(hookKey, true, zeroForOne, exactIn, amount, false);
        assertTrue(vm.revertToState(snapshot));
        Result memory standardResult = _swap(standardKey, false, zeroForOne, exactIn, amount, false);
        assertTrue(vm.revertToStateAndDelete(snapshot));

        console.log("mode / specified", mode, amount);
        _logResult("hook", hookResult);
        _logResult("standard", standardResult);
        if (hookResult.complete && standardResult.complete) {
            _logNetComparison(zeroForOne, exactIn, hookResult, standardResult);
        }
    }

    function _logNetComparison(bool zeroForOne, bool exactIn, Result memory hookResult, Result memory standardResult)
        private
        view
    {
        uint256 referencePrice = FullMath.mulDiv(1 ether, uint256(standardPrice) * standardPrice, Q192);
        uint256 hookOther =
            zeroForOne == exactIn ? hookResult.other : FullMath.mulDiv(hookResult.other, referencePrice, 1 ether);
        uint256 standardOther = zeroForOne == exactIn
            ? standardResult.other
            : FullMath.mulDiv(standardResult.other, referencePrice, 1 ether);
        int256 grossDifference =
            exactIn ? int256(hookOther) - int256(standardOther) : int256(standardOther) - int256(hookOther);
        int256 gasDifference = int256(hookResult.gasUsed) - int256(standardResult.gasUsed);
        console.log("gross advantage USDC micro");
        console.logInt(grossDifference);
        uint256[3] memory prices = [uint256(0.2 gwei), 1 gwei, 10 gwei];
        for (uint256 i; i < prices.length; ++i) {
            int256 additionalGasCost = gasDifference * int256(prices[i]) * int256(referencePrice) / int256(1 ether);
            console.log("gas price wei", prices[i]);
            console.log("net advantage USDC micro");
            console.logInt(grossDifference - additionalGasCost);
        }
    }

    function _swap(PoolKey memory key, bool isHook, bool zeroForOne, bool exactIn, uint256 amount, bool fullRange)
        internal
        returns (Result memory result)
    {
        int256 specified = exactIn ? -int256(amount) : int256(amount);
        uint160 limit;
        if (isHook) {
            try IAggHook(HOOK).estimateTarget(zeroForOne, specified) returns (uint160 target) {
                limit = target;
            } catch (bytes memory reason) {
                result.reverted = true;
                result.quoteFailed = true;
                result.reason = reason;
                return result;
            }
        } else if (fullRange) {
            limit = zeroForOne ? TickMath.MIN_SQRT_PRICE + 1 : TickMath.MAX_SQRT_PRICE - 1;
        } else {
            limit = uint160(uint256(standardPrice) * (zeroForOne ? 95 : 105) / 100);
        }
        uint256 nativeValue;
        if (zeroForOne) {
            nativeValue =
                exactIn ? amount : 2 * FullMath.mulDiv(amount, Q192, uint256(standardPrice) * standardPrice) + 1;
        }
        vm.prank(user, user);
        uint256 startGas = gasleft();
        try router.execute{gas: 16_700_000, value: nativeValue}(key, SwapParams(zeroForOne, specified, limit)) returns (
            int256 amount0, int256 amount1
        ) {
            result.gasUsed = startGas - gasleft();
            int256 specifiedDelta = zeroForOne == exactIn ? amount0 : amount1;
            int256 otherDelta = zeroForOne == exactIn ? amount1 : amount0;
            result.complete = specifiedDelta == specified && (exactIn ? otherDelta > 0 : otherDelta < 0);
            result.filled = uint256(specifiedDelta < 0 ? -specifiedDelta : specifiedDelta);
            result.other = uint256(otherDelta < 0 ? -otherDelta : otherDelta);
        } catch (bytes memory reason) {
            result.reverted = true;
            result.reason = reason;
            result.gasUsed = startGas - gasleft();
        }
    }

    function _logResult(string memory label, Result memory result) private pure {
        console.log(label);
        if (result.reverted) {
            console.log("reverted");
            console.logBytes(result.reason);
        } else {
            console.log("complete", result.complete);
            console.log("filled", result.filled);
            console.log("counter amount", result.other);
            console.log("execution gas", result.gasUsed);
        }
    }
}

contract MainnetEthUsdcCapacityTest is MainnetEthUsdcComparisonTest {
    function testCapacityPriceImpactBoundaries() public view {
        uint256 idealUsdc = FullMath.mulDiv(1 ether, uint256(standardPrice) * standardPrice, Q192);
        Result memory result;
        result.complete = true;

        result.other = (idealUsdc * 9_950 + 9_999) / 10_000;
        assertTrue(_withinImpact(result, true, true, 1 ether, 50));
        --result.other;
        assertFalse(_withinImpact(result, true, true, 1 ether, 50));

        result.other = idealUsdc * 10_050 / 10_000;
        assertTrue(_withinImpact(result, false, false, 1 ether, 50));
        ++result.other;
        assertFalse(_withinImpact(result, false, false, 1 ether, 50));
    }

    function testCapacity041ExactInput() public {
        _measure(true, true);
    }

    function testCapacity041ExactOutput() public {
        _measure(true, false);
    }

    function testCapacity140ExactInput() public {
        _measure(false, true);
    }

    function testCapacity140ExactOutput() public {
        _measure(false, false);
    }

    function _measure(bool zeroForOne, bool exactIn) private {
        uint256 maximum = zeroForOne == exactIn ? 20_000 ether : 30_000_000e6;
        uint256[3] memory thresholds = [uint256(50), 100, 500];
        for (uint256 venue; venue < 2; ++venue) {
            uint256[3] memory best;
            Result[3] memory bestResults;
            for (uint256 i = 1; i <= 8; ++i) {
                uint256 amount = maximum * i / 8;
                Result memory result = _probe(venue == 0, zeroForOne, exactIn, amount);
                for (uint256 j; j < thresholds.length; ++j) {
                    if (_withinImpact(result, zeroForOne, exactIn, amount, thresholds[j])) {
                        best[j] = amount;
                        bestResults[j] = result;
                    }
                }
            }
            for (uint256 j; j < thresholds.length; ++j) {
                uint256 low = best[j];
                uint256 high = low == maximum ? maximum : low + maximum / 8;
                for (uint256 i; i < 17 && high > low + 1; ++i) {
                    uint256 amount = low + (high - low) / 2;
                    Result memory result = _probe(venue == 0, zeroForOne, exactIn, amount);
                    if (_withinImpact(result, zeroForOne, exactIn, amount, thresholds[j])) {
                        low = amount;
                        bestResults[j] = result;
                    } else {
                        high = amount;
                    }
                }
                assertGt(low, 0, "No feasible swap found");
                console.log("CAP venue / impact bps", venue, thresholds[j]);
                console.log("CAP specified", low);
                console.log("CAP counter", bestResults[j].other);
                console.log("CAP gas", bestResults[j].gasUsed);
                console.log("CAP reached search ceiling", low == maximum);
                if (low != maximum) _logBoundary(venue == 0, zeroForOne, exactIn, high, thresholds[j]);
            }
        }
    }

    function _logBoundary(bool isHook, bool zeroForOne, bool exactIn, uint256 amount, uint256 bps) private {
        Result memory result = _probe(isHook, zeroForOne, exactIn, amount);
        if (result.reverted) {
            console.log(result.quoteFailed ? "CAP boundary quote reverted" : "CAP boundary swap reverted");
            console.logBytes(result.reason);
        } else if (!result.complete) {
            console.log("CAP boundary partial fill");
        } else if (!_withinImpact(result, zeroForOne, exactIn, amount, bps)) {
            console.log("CAP boundary exceeds impact");
        } else {
            console.log("CAP boundary passed");
        }
    }

    function _probe(bool isHook, bool zeroForOne, bool exactIn, uint256 amount) private returns (Result memory result) {
        uint256 snapshot = vm.snapshotState();
        result = _swap(isHook ? hookKey : standardKey, isHook, zeroForOne, exactIn, amount, true);
        assertTrue(vm.revertToStateAndDelete(snapshot));
    }

    function _withinImpact(Result memory result, bool zeroForOne, bool exactIn, uint256 amount, uint256 bps)
        private
        view
        returns (bool)
    {
        if (result.reverted || !result.complete) return false;
        uint256 squaredPrice = uint256(standardPrice) * standardPrice;
        uint256 input = exactIn ? amount : result.other;
        uint256 output = exactIn ? result.other : amount;
        if (zeroForOne) {
            uint256 idealOutput = FullMath.mulDiv(input, squaredPrice, Q192);
            return idealOutput != 0 && output * 10_000 >= idealOutput * (10_000 - bps);
        }
        uint256 idealInput = FullMath.mulDiv(output, squaredPrice, Q192);
        return idealInput != 0 && input * 10_000 <= idealInput * (10_000 + bps);
    }
}
