# Assignment 9: Factory Contract

**Course:** Saylani Mass IT Training. Blockchain & Smart Contract Development
**Topic:** Factory pattern, CREATE vs CREATE2
**Tooling:** Solidity 0.8.24 · Foundry

A **factory** is a contract whose job is to **deploy other contracts**. Instead of every user deploying
their own copy by hand, they call the factory, which creates a new child contract, records it, and emits
an event so the frontend can find it.

`WalletFactory` deploys `SimpleWallet` children in two ways:

| Method | Solidity | Opcode | New address depends on |
|---|---|---|---|
| Normal | `new SimpleWallet(owner, name)` | `CREATE` | factory address + factory **nonce** |
| Salted | `new SimpleWallet{salt: salt}(owner, name)` | `CREATE2` | factory address + **salt** + **hash of init code** |

Because CREATE2 does not depend on the nonce, the address can be **predicted before deployment**:

```
address = last 20 bytes of keccak256(0xff ++ factory ++ salt ++ keccak256(creationCode ++ abi.encode(args)))
```

`predictAddress(salt, owner, name)` implements this formula, and the tests prove it equals the deployed
address (and Foundry's `vm.computeCreate2Address`).

- 📘 Full theory notes and a line-by-line code walkthrough (Roman Urdu), including CREATE vs CREATE2 vs
  minimal-proxy clones (EIP-1167): [NOTES.md](NOTES.md)


<!-- sepolia-deployment:start -->

## Sepolia Testnet Deployment (verified on Etherscan)

Deployed with Foundry (`forge script ... --broadcast --verify`) by `0xE4A1B4F4b145eaaE81AAf90211e35A60c1A1d7D4`. Chain ID 11155111.

| Script | Contract | Address (verified source) | Tx |
|---|---|---|---|
| `DeployWalletFactory.s.sol` | WalletFactory | [`0xc8d996652e7c9d4b614767823f56422da10e4956`](https://sepolia.etherscan.io/address/0xc8d996652e7c9d4b614767823f56422da10e4956#code) | [`0xe7896d35…`](https://sepolia.etherscan.io/tx/0xe7896d3556d02637ae25570c4d07e614489be2b1a7ed274449907c6c862d44de) |

<!-- sepolia-deployment:end -->

---

## 1. Project structure

```
09-factory-contract/
├── src/
│   ├── SimpleWallet.sol           Child: owner, factory, name, receive(), withdraw()
│   └── WalletFactory.sol          createWallet (CREATE), createWalletWithSalt (CREATE2), predictAddress
├── test/
│   ├── WalletFactory.t.sol        14 tests (incl. a fuzz test)
│   └── DeployWalletFactory.t.sol  Runs the deploy script
├── script/DeployWalletFactory.s.sol
└── NOTES.md
```

## 2. How to run

```bash
git clone --recursive <this-repo>
cd 09-factory-contract
forge build
forge test -vv

# local deployment
anvil
forge script script/DeployWalletFactory.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --private-key <anvil-private-key>
```

## 3. Contract functions

### WalletFactory
| Function | Description |
|---|---|
| `createWallet(name)` | Deploys a `SimpleWallet` with `new` (CREATE); owner = caller |
| `createWalletWithSalt(name, salt)` | Deploys with `new ...{salt: salt}` (CREATE2); reverts if the same salt + args were used before |
| `predictAddress(salt, owner, name)` *view* | Computes the CREATE2 address before deployment |
| `getWallets()`, `getWalletCount()`, `getWalletsOf(owner)` *view* | All children, count, and children per owner |
| `wallets(i)`, `walletsOf(owner, i)` *view* | Public getters |
| Event `WalletCreated(wallet, owner, name, usedCreate2, salt)` | Emitted for every child |

### SimpleWallet (child)
| Function | Description |
|---|---|
| `constructor(owner, name)` | Stores owner, name, and `factory = msg.sender` |
| `receive()` *payable* | Accepts ETH, emits `Deposited` |
| `withdraw(amount)` | Owner only; sends ETH with `call` |
| `owner()`, `factory()`, `name()`, `balance()` *view* | Reads |

## 4. Concepts → where in code

| Concept | Where |
|---|---|
| Factory pattern | `WalletFactory` deploys `SimpleWallet` |
| `new` keyword (CREATE) | `createWallet`: `new SimpleWallet(msg.sender, name)` |
| CREATE address depends on nonce | Test `test_CreateAddress_DependsOnFactoryNonce` (`vm.computeCreateAddress`) |
| CREATE2 with salt | `createWalletWithSalt`: `new SimpleWallet{salt: salt}(...)` |
| Address prediction formula | `predictAddress`: `keccak256(0xff, factory, salt, keccak256(initCode))` |
| `type(C).creationCode` | `predictAddress` builds the init code |
| Constructor args are part of init code | `abi.encode(owner, name)` appended; test `test_Create2_SameSaltDifferentArgsGivesDifferentAddress` |
| Same salt twice reverts | Test `test_RevertWhen_SameSaltDeployedTwice` |
| `msg.sender` inside child constructor = factory | `SimpleWallet.factory` |
| Registry of children (array + mapping) | `wallets`, `walletsOf` |
| Events for off-chain indexing | `WalletCreated` |
| Deploy script tested | `test/DeployWalletFactory.t.sol` |

> **Clones (EIP-1167)** are explained in NOTES.md but not implemented, to keep the code simple
> and free of external dependencies.

## 5. Test results

```
Ran 1 test for test/DeployWalletFactory.t.sol:DeployWalletFactoryTest
[PASS] test_DeployScript_DeploysWorkingFactory()
Suite result: ok. 1 passed; 0 failed; 0 skipped

Ran 14 tests for test/WalletFactory.t.sol:WalletFactoryTest
[PASS] testFuzz_PredictAddressMatches(bytes32,address,string) (runs: 256)
[PASS] test_ChildWallet_ReceiveAndOwnerWithdraw()
[PASS] test_Create2_DifferentFactoryGivesDifferentAddress()
[PASS] test_Create2_EmitsEventWithSalt()
[PASS] test_Create2_MatchesFoundryComputeCreate2Address()
[PASS] test_Create2_PredictedAddressEqualsDeployed()
[PASS] test_Create2_SameSaltDifferentArgsGivesDifferentAddress()
[PASS] test_CreateAddress_DependsOnFactoryNonce()
[PASS] test_CreateWallet_DeploysChildWithCorrectData()
[PASS] test_CreateWallet_EmitsEvent()
[PASS] test_CreateWallet_StoresInArrayAndCount()
[PASS] test_RevertWhen_ChildWithdrawMoreThanBalance()
[PASS] test_RevertWhen_NonOwnerWithdrawsFromChild()
[PASS] test_RevertWhen_SameSaltDeployedTwice()
Suite result: ok. 14 passed; 0 failed; 0 skipped

Ran 2 test suites: 15 tests passed, 0 failed, 0 skipped (15 total tests)
```
