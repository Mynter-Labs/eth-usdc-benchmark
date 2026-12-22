# Comparativa ETH/USDC en Ethereum mainnet

Proyecto Foundry independiente que compara el hook desplegado de Atlas con
una pool Uniswap v4 ETH/USDC sin hook. Incluye la comparación de outputs y
gas, y las pruebas de capacidad por dirección y modalidad.

Los resultados y sus limitaciones están en [RESULTADOS.md](./RESULTADOS.md).
En el bloque 26685271, el hook obtuvo generalmente mejores precios para
operaciones medianas y grandes, mientras que la pool estándar consumió menos
gas y tendió a favorecer operaciones pequeñas.

## Requisitos

- Foundry compatible con Solidity 0.8.31 y EVM Osaka. Los resultados se
  generaron con Forge 1.9.0.
- RPC de Ethereum mainnet con acceso al estado histórico del bloque 26685271.

## Instalar dependencias

Desde esta carpeta, instala las revisiones usadas en la prueba original:

```sh
forge install --no-git foundry-rs/forge-std@620536fa5277db4e3fd46772d5cbc1ea0696fb43
forge install --no-git Uniswap/v4-core@59d3ecf53afa9264a16bba0e38f4c5d2231f80bc
```

Configura el RPC como variable de entorno; no añadas credenciales al repositorio:

```sh
export ETH_RPC_URL="https://tu-rpc-de-mainnet"
```

## Ejecutar

Comparación de outputs y gas:

```sh
LIVE_FORK_BLOCK=26685271 forge test \
  --match-contract '^MainnetEthUsdcComparisonTest$' \
  --match-test testCompareDeployedHookAndStandardPool --isolate -vv
```

Capacidad a diferentes niveles de impacto:

```sh
LIVE_FORK_BLOCK=26685271 forge test \
  --match-contract '^MainnetEthUsdcCapacityTest$' \
  --match-test 'testCapacity041|testCapacity140' --isolate -vv
```

Cada swap parte del mismo fork. El hook usa su código real, sin reemplazarlo;
la prueba solo financia una cuenta simulada. Los resultados son específicos
del bloque y no garantizan la ejecución ni el precio en otro estado.
