# Notes 09: Factory Contract (CREATE vs CREATE2)

> Practical project: `09-factory-contract/src/` (WalletFactory, SimpleWallet)
> Tests: `forge test` (15 tests). Code walkthrough isi file ke aakhir mein hai.

**Factory** ek aisa contract hai jis ka kaam **dusre contracts banana (deploy karna)** hai. User khud contract deploy nahi karta, balki factory ka ek function call karta hai, aur factory naya contract bana kar us ka address record kar leti hai.

---

## 1. Misaal (analogy)

**Factory = car ki factory. Child contract = car.**
- Design (blueprint) ek hi hai: `SimpleWallet` ka code.
- Har customer ke liye nayi car banti hai, us pe customer ka **naam** aur **malik** likha hota hai.
- Factory ka register (`wallets` array) yaad rakhta hai ke kaun kaun si car bani.
- **CREATE** = car ko agla serial number mil jata hai (1, 2, 3...). Pehle se nahi pata kaunsa milega jab tak line mein kitni cars hain na pata ho.
- **CREATE2** = customer **pehle se number plate chun leta hai** (salt). Car banne se pehle hi pata hai us ki plate kya hogi. Ek plate do dafa nahi mil sakti.

---

## 2. Factory kyun? ⭐

| Fayda | Matlab |
|---|---|
| Aasaani | User ko bytecode deploy nahi karna, bas ek function call |
| Record | Saare children ek jagah (`getWallets()`), frontend ke liye aasaan |
| Bharosa | Har child **same code** se bana, koi badla hua contract nahi |
| Events | `WalletCreated` se frontend/indexer ko naye contracts ka pata chalta hai |
| Asal misaalein | **Uniswap V2 Factory** (har token pair ka naya Pair contract), Safe ki ProxyFactory, crowdfunding Campaign factory |

---

## 3. CREATE vs CREATE2 vs Clones ⭐⭐⭐

| | CREATE | CREATE2 | Clone (EIP-1167) |
|---|---|---|---|
| Solidity | `new C(args)` | `new C{salt: s}(args)` | `Clones.clone(impl)` (OpenZeppelin) |
| Address kis pe depend | deployer + **nonce** | deployer + **salt** + **hash(initCode)** | CREATE ya CREATE2 jaisa (cloneDeterministic) |
| Pehle se predict? | Sirf agar nonce pata ho | ✅ hamesha | ✅ deterministic version mein |
| Same cheez dobara? | Har dafa naya address | Same salt + same code = **revert** | Same salt = revert |
| Gas | Poora bytecode deploy (mehnga) | Poora bytecode (mehnga) | Sirf **45 byte** ka proxy (bohat sasta) |
| Constructor | Chalta hai | Chalta hai | ❌ nahi chalta, `initialize()` function chahiye |

### 3.1 CREATE (normal `new`)
```
address = last 20 bytes of keccak256(rlp(deployer, nonce))
```
- Contract ka nonce **1** se shuru hota hai aur har `new` pe +1 hota hai. (EOA ka nonce har transaction pe barhta hai.)
- Same arguments do dafa do, phir bhi **do alag** addresses (test `test_CreateAddress_DependsOnFactoryNonce`).

### 3.2 CREATE2 (salt ke saath) ⭐
```
address = last 20 bytes of keccak256( 0xff ++ deployer ++ salt ++ keccak256(initCode) )
initCode = creationCode ++ abi.encode(constructor args)
```
| Hissa | Kya hai | Kyun |
|---|---|---|
| `0xff` | Ek fixed byte | Taake CREATE ke formula se kabhi takraaye nahi |
| `deployer` | Factory ka address | Alag factory = alag address |
| `salt` | 32 byte, user ki marzi | Hamari "number plate" |
| `keccak256(initCode)` | Code + constructor args ka hash | Alag code ya alag args = alag address |

- **Nonce shamil nahi**, is liye address pehle se nikala ja sakta hai.
- Use cases: deploy se **pehle** address pe ETH bhej dena (counterfactual wallets, Account Abstraction), har chain pe **same address** pe contract deploy karna, Uniswap V2 mein pair ka address bina storage parhe nikal lena.

### 3.3 Clones / minimal proxy (EIP-1167) (sirf theory)
- Ek **implementation** contract ek dafa deploy hota hai. Har clone sirf ek chhota sa (45 byte) proxy hai jo har call **`delegatecall`** se implementation ko aage bhej deta hai.
- Storage **clone ki apni** hoti hai, code implementation ka.
- Bohat sasta, magar constructor nahi chalta, is liye `initialize(owner, name)` banana parta hai aur us ko **sirf ek dafa** chalne dena parta hai (warna koi bhi owner ban jaye).
- Is project mein implement nahi kiya taake code simple rahe aur OpenZeppelin dependency na lage. DelegateCall wale assignment mein yeh behtar samajh aayega.

---

## 4. Key concepts

### 4.1 `new` keyword
```solidity
SimpleWallet wallet = new SimpleWallet(msg.sender, name);
```
- Factory ke andar `new` = **CREATE** opcode. Constructor chalta hai aur return mein contract ka **reference** milta hai.
- Child ke constructor mein **`msg.sender` = factory**, user nahi. Is liye owner ko argument (`msg.sender` of factory) ke taur pe bhejna parta hai.

### 4.2 `type(C).creationCode` ⭐
- Contract ka **deploy wala bytecode** (constructor + runtime code ko return karne wala code).
- Constructor arguments is ke **peeche** chipka diye jate hain: `abi.encodePacked(creationCode, abi.encode(owner, name))`. Yeh poora cheez **initCode** hai.
- `runtimeCode` alag cheez hai: woh code jo deploy hone ke baad chain pe rehta hai.

### 4.3 bytes32 → address conversion
```solidity
return address(uint160(uint256(hash)));
```
`bytes32` (32 byte) → `uint256` → `uint160` (aakhri **20 byte** rakhe, pehle 12 phenk diye) → `address`.

### 4.4 Same salt dobara = revert ⭐
- CREATE2 us address pe deploy karta hai jahan pehle se code ho to **fail** hota hai, aur Solidity ka `new` revert kar deta hai.
- Note: collision pe EVM di hui **saari gas kha jati hai**, is liye test mein gas bohat zyada dikhti hai (~1 billion, Foundry ki test gas limit).
- **Same salt, alag args** (jaise alag owner) = alag initCode hash = **alag address**, koi revert nahi.
- Hamare factory mein owner = `msg.sender` constructor args mein hai. Is liye Ali aur Sara same salt use karein to bhi takraate nahi. Is se **front-running** bhi rukti hai: koi aur Ali ka salt chura kar Ali ke address pe apna wallet nahi bana sakta.

---

## 5. Code walkthrough

### Part 1: SimpleWallet (child)
```solidity
address public immutable owner;
address public immutable factory;
string public name;

constructor(address _owner, string memory _name) {
    owner = _owner;           // asal malik (user)
    factory = msg.sender;     // = WalletFactory ka address
    name = _name;
}
```
- `immutable` sirf value types ke liye hai, is liye `string name` normal storage variable hai.
- `factory = msg.sender` prove karta hai ke child ko factory ne banaya (test `test_CreateWallet_DeploysChildWithCorrectData`).

```solidity
receive() external payable { emit Deposited(msg.sender, msg.value); }
function withdraw(uint256 amount) external {
    if (msg.sender != owner) revert NotOwner(msg.sender);
    emit Withdrawn(owner, amount);
    (bool ok,) = owner.call{value: amount}("");
    if (!ok) revert TransferFailed();
}
```
- Child ek chhota sa wallet hai: koi bhi ETH daal sakta hai, sirf owner nikal sakta hai.

### Part 2: Factory ka storage aur event
```solidity
SimpleWallet[] public wallets;                       // saare children
mapping(address => address[]) public walletsOf;      // owner => us ke wallets
event WalletCreated(address indexed wallet, address indexed owner, string name, bool usedCreate2, bytes32 salt);
```
- Array mein type `SimpleWallet` hai (address nahi). Contract type bhi andar se address hi hota hai, `address(wallet)` se convert.

### Part 3: createWallet (CREATE) ⭐
```solidity
function createWallet(string calldata name) external returns (address) {
    SimpleWallet wallet = new SimpleWallet(msg.sender, name);
    _record(wallet, false, bytes32(0));
    return address(wallet);
}
```
- `msg.sender` (factory mein) = user, woh child ka owner ban gaya.
- CREATE mein salt nahi hota, is liye event mein `bytes32(0)`.

### Part 4: createWalletWithSalt (CREATE2) ⭐
```solidity
function createWalletWithSalt(string calldata name, bytes32 salt) external returns (address) {
    SimpleWallet wallet = new SimpleWallet{salt: salt}(msg.sender, name);
    _record(wallet, true, salt);
    return address(wallet);
}
```
- Sirf `{salt: salt}` ka farq hai, aur compiler CREATE ki jagah CREATE2 use karta hai.

### Part 5: predictAddress ⭐⭐ (sab se important)
```solidity
function predictAddress(bytes32 salt, address owner, string calldata name) public view returns (address) {
    bytes memory initCode = abi.encodePacked(type(SimpleWallet).creationCode, abi.encode(owner, name));   // 1
    bytes32 hash = keccak256(abi.encodePacked(bytes1(0xff), address(this), salt, keccak256(initCode)));   // 2
    return address(uint160(uint256(hash)));                                                                // 3
}
```
1. **initCode** = child ka creation bytecode + constructor args (ABI-encoded). Args ko `abi.encode` se encode kiya, kyunke constructor bhi aise hi parhta hai.
2. Formula: `0xff` + factory (`address(this)`) + salt + initCode ka hash, sab packed, phir keccak256.
3. 32 byte hash ke aakhri 20 byte = address.
- `view` hai, deploy kuch nahi karta, sirf hisaab lagata hai. Is liye gas free (bahar se call pe).
- ⚠️ `owner` wahi dena jo deploy karte waqt `msg.sender` hoga, warna prediction ghalat.

### Part 6: _record (internal helper)
```solidity
function _record(SimpleWallet wallet, bool usedCreate2, bytes32 salt) internal {
    wallets.push(wallet);
    walletsOf[msg.sender].push(address(wallet));
    emit WalletCreated(address(wallet), msg.sender, wallet.name(), usedCreate2, salt);
}
```
- Dono create functions ka common kaam ek jagah. `internal` hai, bahar se call nahi ho sakta.
- `internal` function mein `msg.sender` wahi rehta hai (user), kyunke yeh nayi call nahi, sirf code jump hai.

---

## 6. Tests ka khulasa

| Test | Kya prove karta hai |
|---|---|
| `test_CreateWallet_DeploysChildWithCorrectData` | Child ka owner = user, factory = factory, name sahi |
| `test_CreateWallet_StoresInArrayAndCount` | Array, count, `walletsOf` sahi |
| `test_CreateAddress_DependsOnFactoryNonce` | CREATE address = `vm.computeCreateAddress(factory, nonce)` |
| `test_Create2_PredictedAddressEqualsDeployed` ⭐ | `predictAddress` == deployed address |
| `test_Create2_MatchesFoundryComputeCreate2Address` | Hamara formula == Foundry ka formula |
| `test_RevertWhen_SameSaltDeployedTwice` ⭐ | Same salt + args dobara → revert |
| `test_Create2_SameSaltDifferentArgsGivesDifferentAddress` | Alag owner → alag address |
| `test_Create2_DifferentFactoryGivesDifferentAddress` | Alag factory → alag address |
| `testFuzz_PredictAddressMatches` | Random salt/owner/name ke liye bhi prediction sahi |
| Child tests | receive, owner withdraw, non-owner revert, zyada withdraw revert |
| `DeployWalletFactory.t.sol` | Deploy script factory banata hai aur woh kaam karti hai |

---

## 7. Aam ghaltiyan ⚠️

1. **Child constructor mein `owner = msg.sender`** likhna → owner factory ban jati hai, user nahi.
2. **predictAddress mein constructor args bhool jana** → sirf creationCode ka hash, address ghalat.
3. **Args ko `abi.encodePacked` se encode karna** → constructor `abi.encode` format expect karta hai, address ghalat.
4. `address(this)` ki jagah `msg.sender` formula mein daalna → deployer **factory** hai, user nahi.
5. Socha ke same salt hamesha revert karega. Sirf **same salt + same initCode + same factory** pe revert.
6. Socha ke CREATE2 address chain ke nonce pe depend karta hai. Nahi.
7. Clone mein constructor pe bharosa karna. Clone mein constructor **nahi chalta**, `initialize` chahiye.
8. Bohat saare children ka array return karna → bara array = zyada gas / RPC limit.

---

## 8. Ek line mein yaad karo
- **Factory** = contract jo contracts banata hai (`new`)
- **CREATE** = address = hash(deployer, **nonce**) → pehle se nahi pata, har dafa naya
- **CREATE2** = address = hash(**0xff**, deployer, **salt**, hash(**initCode**)) → pehle se pata
- **initCode** = `creationCode` + `abi.encode(args)`
- **Same salt + same code** = revert. **Alag args** = alag address
- **Child constructor mein msg.sender** = factory
- **Clone (EIP-1167)** = 45 byte proxy + delegatecall, sasta, constructor nahi → `initialize`
- **bytes32 → address** = `address(uint160(uint256(hash)))`
- Asal misaal: **Uniswap V2 Factory** CREATE2 se pairs banata hai
