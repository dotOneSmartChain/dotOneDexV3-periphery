// SPDX-License-Identifier: GPL-2.0-or-later
import '@DotOneSwap/v3-core/contracts/interfaces/IDotOneSwapV3Pool.sol';

pragma solidity >=0.6.0;

import '../libraries/PoolTicksCounter.sol';

contract PoolTicksCounterTest {
    using PoolTicksCounter for IDotOneSwapV3Pool;

    function countInitializedTicksCrossed(
        IDotOneSwapV3Pool pool,
        int24 tickBefore,
        int24 tickAfter
    ) external view returns (uint32 initializedTicksCrossed) {
        return pool.countInitializedTicksCrossed(tickBefore, tickAfter);
    }
}
