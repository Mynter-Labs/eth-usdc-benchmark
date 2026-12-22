# Comparativa ETH/USDC en Ethereum mainnet

## Resumen

En el bloque **26685271** (22 de diciembre de 2026, 10:14:35 UTC), el hook
ofreció un precio bruto mejor en la mayoría de los tamaños comparados, pero
consumió más gas. Para swaps pequeños, la pool estándar suele ofrecer un
resultado neto mejor. En los swaps medianos y grandes de esta muestra, el
ahorro por mejor ejecución generalmente compensó ese gas adicional.

Estos resultados describen únicamente el estado de ese bloque. No garantizan
precios, capacidad ni costes en otros momentos.

## Configuración y metodología

- **Hook:** pool ETH/USDC, fee 0, tick spacing 1, hook
  `0x52bf1A8075581C2E40854D3ECe7181e1Fb41258B`.
- **Referencia:** pool Uniswap v4 ETH/USDC sin hook, fee LP 500 (0,05%),
  tick spacing 10. En el bloque analizado, el protocolo añadía 125 pips por
  dirección; el fee combinado era 625 pips (0,0625%).
- **Precio de referencia:** 1 ETH = **1.466,788870 USDC**, calculado a partir
  del precio inicial de la pool estándar.
- **Fork:** cada operación parte del mismo estado inicial; no se sustituye el
  código desplegado del hook. El usuario de prueba recibe fondos simulados.
- **Gas:** se evalúan precios efectivos hipotéticos de **0,2, 1 y 10 gwei**.
  La base fee del bloque fue aproximadamente 0,1932 gwei; 0,2 gwei es un
  escenario ilustrativo, no una estimación de inclusión.
- **Comparación neta:** el gas de cada ejecución se convierte a USDC al precio
  de referencia. Para entrada exacta se compara el output menos gas; para
  salida exacta se compara el input más gas. Un valor positivo favorece al hook.

La medición de gas incluye el router y sus registros de prueba, pero excluye el
gas intrínseco de transacción, aprobaciones y la cotización previa del target
del hook. Se supone que los costes omitidos son iguales para ambas alternativas;
la integración real puede alterar el resultado. No se descuentan costes de
MEV ni variaciones de precio entre cotización y ejecución.

Para las comparaciones de output, la pool estándar usa un límite de sqrt price
de ±5% respecto a su precio inicial; esto equivale a un movimiento de precio de
aproximadamente −9,75% o +10,25%, no de ±5%. El hook recibe su target estimado,
que **no es un límite estricto equivalente**. Las operaciones parciales no se
comparan como si fueran completas.

## Resultados netos

La siguiente tabla muestra la **ventaja del hook en USDC equivalentes** frente
a la pool estándar, después de descontar el gas de ambas. Un valor negativo
favorece a la pool estándar. Los valores están redondeados a 0,001 USDC.

| Operación | Cantidad especificada | 0,2 gwei | 1 gwei | 10 gwei |
|---|---:|---:|---:|---:|
| ETH → USDC, entrada exacta | 0,01 ETH | -0,048 | -0,276 | -2,837 |
| | 0,1 ETH | +0,001 | -0,265 | -3,258 |
| | 1 ETH | +1,048 | +0,570 | -4,806 |
| | 5 ETH | +19,439 | +18,931 | +13,224 |
| | 10 ETH | +73,706 | +73,114 | +66,451 |
| ETH → USDC, salida exacta | 10 USDC | -0,048 | -0,262 | -2,674 |
| | 100 USDC | -0,013 | -0,265 | -3,093 |
| | 1.000 USDC | +0,535 | +0,070 | -5,153 |
| | 10.000 USDC | +35,402 | +34,522 | +24,615 |
| | 100.000 USDC | +3.867,552 | +3.866,882 | +3.859,350 |
| USDC → ETH, entrada exacta | 10 USDC | -0,082 | -0,417 | -4,185 |
| | 100 USDC | -0,095 | -0,430 | -4,198 |
| | 1.000 USDC | +0,098 | -0,237 | -4,005 |
| | 10.000 USDC | +34,422 | +34,122 | +30,738 |
| | 100.000 USDC | +3.039,069 | +3.038,716 | +3.034,751 |
| USDC → ETH, salida exacta | 0,01 ETH | -0,079 | -0,398 | -3,994 |
| | 0,1 ETH | -0,095 | -0,415 | -4,011 |
| | 1 ETH | +0,437 | +0,117 | -3,479 |
| | 5 ETH | +18,285 | +17,999 | +14,783 |
| | 10 ETH | +76,310 | +76,062 | +73,273 |

### Ejemplos de output y gas

| Operación | Hook | Pool estándar | Gas hook / estándar |
|---|---:|---:|---:|
| Vender 0,01 ETH | 14,667189 USDC | 14,658641 USDC | 333.432 / 139.457 |
| Vender 1 ETH | 1.466,243407 USDC | 1.465,076355 USDC | 546.782 / 139.529 |
| Vender 5 ETH | 7.329,075069 USDC | 7.309,509443 USDC | 571.862 / 139.507 |
| Vender 1.000 USDC | 0,6812071134 ETH | 0,6810830668 ETH | 431.275 / 145.810 |
| Recibir 1 ETH | cuesta 1.467,987620 USDC | cuesta 1.468,504321 USDC | 418.306 / 145.883 |

Para 100 USDC de entrada hacia ETH, el hook obtuvo peor output incluso antes
de descontar gas: aproximadamente 0,06812349 ETH frente a 0,06813100 ETH.
Las diferencias muy pequeñas, como la ventaja neta de 0,001 USDC para
0,1 ETH a 0,2 gwei, no deben interpretarse como una ventaja robusta.

### Gas de equilibrio aproximado

Es el precio de gas al que la ventaja bruta observada del hook iguala su gas
adicional, manteniendo constantes precios y consumo:

| Operación | Gas de equilibrio |
|---|---:|
| Vender 1 ETH | ~1,95 gwei |
| Comprar exactamente 1.000 USDC | ~1,12 gwei |
| Vender 1.000 USDC | ~0,43 gwei |
| Comprar exactamente 1 ETH | ~1,29 gwei |

Por encima de esos valores, la pool estándar resulta mejor en esos casos
concretos. No son umbrales generales para otros importes o bloques.

## Capacidad estimada

La capacidad se estimó buscando la mayor cantidad ejecutable encontrada con un
deterioro máximo del precio medio frente al precio inicial de la pool estándar,
**incluidas las comisiones del swap, pero no el coste del gas**. En ETH → USDC
se limita la reducción de output; en USDC → ETH, el aumento de coste en USDC.

Cada celda muestra **hook / pool estándar**. La cantidad está expresada en el
token especificado en la primera columna:

| Operación | Deterioro ≤ 0,5% | ≤ 1% | ≤ 5% |
|---|---:|---:|---:|
| ETH → USDC, entrada ETH | 271,20 / 8,08 ETH | 1.200,12 / 17,39 ETH | 9.203,60 / 89,64 ETH |
| ETH → USDC, salida USDC | 395.908 / 11.787 USDC | 1.742.362 / 25.262 USDC | 12.791.576 / 124.912 USDC |
| USDC → ETH, entrada USDC | 1.125.497 / 11.787 USDC | 2.579.956 / 25.291 USDC | 13.837.337 / 153.894 USDC |
| USDC → ETH, salida ETH | 764,08 / 8,01 ETH | 1.741,58 / 17,07 ETH | 8.963,05 / 99,90 ETH |

En estas pruebas el hook enruta hacia liquidez externa: la tabla **no** mide
únicamente la liquidez de su propia pool. Se aplicó un presupuesto de
16,7 millones de gas a la llamada de swap y se excluyó la cotización previa.
La búsqueda exploró hasta 20.000 ETH o 30 millones de USDC. Los valores son
aproximaciones, no máximos globales demostrados; la ruta puede no comportarse
de manera monótona.

Por separado, al solicitar un swap de **100 ETH de entrada**, el hook lo
completó; la pool estándar solo ejecutó **86,81 ETH** bajo su límite de sqrt
price de ±5%. Esto es una comparación de ejecución con esos límites
particulares, no una prueba de capacidad absoluta de la pool estándar.

## Cuándo favorece cada alternativa

**Hook**

- Favorece operaciones en las que el ahorro por mejor precio supera el gas
  adicional. En esta muestra, los swaps desde 5 ETH o 10.000 USDC resultaron
  favorables incluso a 10 gwei.
- Puede acceder a más liquidez mediante rutas externas, reduciendo el impacto
  frente a una sola pool.
- Como contrapartida, consume más gas y depende de la disponibilidad y el
  comportamiento de pools y llamadas externas. Su target estimado no ofrece la
  misma protección que un límite estricto de precio.

**Pool estándar**

- Favorece normalmente operaciones pequeñas o con gas elevado, gracias a una
  ejecución más simple y barata.
- Permite establecer un límite explícito de precio en el swap.
- Su liquidez individual puede producir mayor impacto o fills parciales en
  operaciones grandes. Otra pool estándar, otro fee o un agregador podrían
  producir resultados diferentes.

La decisión de producción debe comparar cotizaciones recientes **netas de gas**,
comprobar la cantidad efectivamente ejecutada y aplicar la protección de
precio adecuada para cada integración.

## Reproducir

Con el RPC de Ethereum configurado en Foundry:

```sh
LIVE_FORK_BLOCK=26685271 forge test \
  --match-contract '^MainnetEthUsdcComparisonTest$' \
  --match-test testCompareDeployedHookAndStandardPool --isolate -vv
```

```sh
LIVE_FORK_BLOCK=26685271 forge test \
  --match-contract '^MainnetEthUsdcCapacityTest$' \
  --match-test 'testCapacity041|testCapacity140' --isolate -vv
```

La implementación de las pruebas está en
[MainnetEthUsdcComparison.t.sol](./test/MainnetEthUsdcComparison.t.sol).
Consulta el [README](./README.md) para instalar las dependencias.
