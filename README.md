# Fabric Lab 2 · Trade an asset between organizations

A seller lists a handloom machine. A buyer agrees to buy it. An auditor needs to know who owns the machine, but neither business wants to disclose its price to the auditor. A database operated by the seller could show all three parties the same webpage. The reason to use Fabric here is that **the seller cannot make a valid ownership transfer on its own**. The buyer’s peer must endorse it, and each organization can check the result on its own ledger.

You will run a JavaScript DApp, add one small query to its chaincode and REST API, deliberately fail a trade, then complete it. Your evidence is one asset ID, the ownership both trading peers report, and what a third organization can and cannot do. Settlement transfers the ledger record of ownership. Payment is outside the exercise.

The trading scenario is adapted from Hyperledger Fabric’s official secured asset transfer example. The original sample is in Go. [Official scenario](https://hyperledger-fabric.readthedocs.io/en/latest/secured_asset_transfer/secured_private_asset_transfer_tutorial.html) · [Official sample](https://github.com/hyperledger/fabric-samples/tree/main/asset-transfer-secured-agreement)

| Checkpoint | What you will show 
| --- | --- |
| 1 | Two peer organizations on one channel
| 2 | Your own JavaScript query in a deployed contract
| 3 | One listing, read from two desks
| 4 | Org3 joins and reads the earlier listing, but cannot trade
| 5 | Two private prices, one rejected transfer and one committed transfer
| 6 | The same receipt in CouchDB and after restarting


## From Lab 1 and Ethereum to this DApp

In Fabric Lab 1 you invoked `TransferAsset` as Org1, then read `asset6` as Org2. There was **one transfer and two observations**. This time the owner is an organization identified by Fabric, and chaincode checks who may change it.

| Question | Ethereum voting lab | Fabric trading lab |
| --- | --- | --- |
| Who signs for the user? | MetaMask signed with the selected Ethereum account. | Each local Express desk uses one enrolled user’s certificate and private key. An organization’s CA issues identities. Its MSP (Membership Service Provider) defines which identities Fabric trusts for that organization. |
| How does a button reach the contract? | Ethers.js used a provider, signer, contract address and ABI. | The browser calls an Express URL. The server uses Fabric Gateway to select a channel, chaincode name and transaction function. |
| Who can see the data? | Voting state was readable by clients of the Anvil chain. Anvil was your local development node. | Channel members share the public asset record. Each trader’s private collection holds its own agreement. Here **public** means visible to channel members. |
| What makes a write count? | A signed transaction was included in a block. | Endorsing peers simulate a proposal and sign its result. The orderer sequences transactions into blocks. Peers validate them and apply valid writes to world state. This lab has no gas fee or native payment token. |

A **channel** has its own membership, policies and ledger. A peer joins it to receive its blocks. Separate channels can have different memberships and histories. This exercise uses **one channel**, `mychannel`, first with two peer organizations, then with three. A **private data collection** narrows who receives particular data *within* that channel. A **chaincode rule** decides which signed requests the application accepts. Watch these three ideas separately as you work.

## Start here on a lab-room PC

**New class on the shared `student` login:** Follow the [Fabric Lab Fixer & Verification Guide](https://docs.google.com/document/d/1af4qsUQM3wzoAD16syrtiSHanK3I0cjP0mC5mwavjZE/edit?tab=t.0) (Section 1) first. Use this for either Lab 1 or the trading lab, even if the previous class ran the same exercise. Once the reset checks pass, continue below.

**Returning from a break in the same class, or working on your own PC:** Continue with your current installation. Use Checkpoint 6 to pause and resume a trade.

## Before class · Set up a workstation

Use a Bash terminal on Ubuntu. For WSL2, keep both folders in the Linux filesystem and enable Docker integration for the distribution. You need Git, curl, jq, Docker Engine with the Compose plugin, Node.js 22.12 or later and npm. The class path below uses Node 22.

**1. Check this PC first.** Run these in a terminal as your usual lab user. `docker info` should reach a running daemon without `sudo`.

```bash
git --version
curl --version
jq --version
docker compose version
docker info --format '{{.ServerVersion}}'
node --version
npm --version
```

**If `docker info` reports `permission denied` on `/var/run/docker.sock`:** Do **not** run Fabric or `npm` commands with `sudo` (that corrupts cryptographic file permissions). Activate the `docker` group in your current terminal, then re-test `docker info`:

```bash
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
newgrp docker
docker info --format '{{.ServerVersion}}'
```

`newgrp docker` applies only to the terminal where you ran it — run `newgrp docker` in any other open terminal too, or sign out of Ubuntu and sign back in so all terminals inherit the `docker` group. If `DOCKER_HOST` was set to a wrong socket path, clear it with `unset DOCKER_HOST`.

<details>
<summary><b>Install missing tools on a fresh Ubuntu PC</b></summary>

On a fresh Ubuntu 24.04 installation using Ubuntu packages, run the following as the workstation owner. On a managed PC, have the lab administrator install missing system packages. If Docker Engine or Docker Desktop is already installed, use its matching Compose plugin. [Ubuntu Compose package](https://packages.ubuntu.com/noble-updates/docker-compose-v2) · [Docker’s Ubuntu installation guide](https://docs.docker.com/engine/install/ubuntu/)

```bash
sudo apt update
sudo apt install -y git curl jq ca-certificates docker.io docker-compose-v2
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
```

If `apt` reports a package conflict (`pkgProblemResolver::Resolve generated breaks`), this PC already has `docker-ce` installed — skip `docker.io` and run `sudo apt install -y git curl jq ca-certificates docker-compose-plugin` instead.

Sign out and back in for Docker group membership to take effect, then repeat `docker info`. Run subsequent Fabric and npm commands as your regular user.

If Node is missing or too old, use nvm. For a fresh user account without nvm, install it once using the command below. [nvm installation](https://github.com/nvm-sh/nvm/tree/v0.40.3#installing-and-updating)

```bash
git clone --branch v0.40.3 --depth 1 https://github.com/nvm-sh/nvm.git "$HOME/.nvm"
```

With nvm installed, run the following in Bash. If a new terminal cannot find Node, repeat the first and last commands there.

```bash
source "$HOME/.nvm/nvm.sh"
nvm install 22
nvm use 22
```

</details>

**2. Locate the Fabric tools from Lab 1.** The expected folder is `~/fabric-lab/fabric-samples`. If yours is elsewhere, use its absolute path for `FABRIC_SAMPLES` in Terminal A. Run the checks below. A Git revision, versions for both tools and `Fabric config found` mean you can skip the installer.

```bash
export FABRIC_SAMPLES="$HOME/fabric-lab/fabric-samples"
git -C "$FABRIC_SAMPLES" rev-parse HEAD
"$FABRIC_SAMPLES/bin/peer" version
"$FABRIC_SAMPLES/bin/fabric-ca-client" version
test -f "$FABRIC_SAMPLES/config/core.yaml" && echo 'Fabric config found'
```

**If you already have the tools from Lab 1**, run this in Terminal A. It obtains the course revision if your checkout lacks it. The network script copies that revision into the trading folder, so your Lab 1 branch and working files stay in place.

```bash
samples_revision=5789681b4f4d24e58fa40f19a69f5496892374b6
git -C "$FABRIC_SAMPLES" cat-file -e "$samples_revision:test-network/network.sh" ||
  git -C "$FABRIC_SAMPLES" fetch https://github.com/hyperledger/fabric-samples.git "$samples_revision"
```

<details>
<summary><b>Install Fabric on a clean PC</b></summary>

Run this block **once in a new installation folder** on a clean PC. The official installer downloads the CLI binaries, CA tools, configuration, Git samples and Docker images. We pin the samples revision because this lab uses its test-network scripts. Keep an existing Lab 1 checkout in place. If its files are incomplete, install into a separate empty folder and set `FABRIC_SAMPLES` to the new checkout. [Fabric installation guide](https://hyperledger-fabric.readthedocs.io/en/release-2.5/install.html) · [Course samples revision](https://github.com/hyperledger/fabric-samples/tree/5789681b4f4d24e58fa40f19a69f5496892374b6)

```bash
mkdir -p "$HOME/fabric-lab"
cd "$HOME/fabric-lab"
curl -fL https://raw.githubusercontent.com/hyperledger/fabric/f1f5e006a6301b5c98611b24a7ec4aeeda6c283a/scripts/install-fabric.sh -o install-fabric.sh &&
  bash install-fabric.sh --fabric-version 2.5.16 --ca-version 1.5.15 samples binary docker &&
  git -C fabric-samples checkout --detach 5789681b4f4d24e58fa40f19a69f5496892374b6
```

Repeat the Fabric tool checks above. For a class image, also pre-download the JavaScript chaincode builder and the database image.

```bash
docker pull hyperledger/fabric-nodeenv:2.5
docker pull couchdb:3.4.2
```

</details>

**3. Clone and open the application folder.** Open **Terminal A** and clone `Fabric_Asset_Trading_dApp` into `~/Blockchain-Lab/` so it sits side by side with `~/fabric-lab/fabric-samples`. (On a shared lab PC, if an old modified copy already exists from a previous section, remove it first with `rm -rf "$HOME/Blockchain-Lab/Fabric_Asset_Trading_dApp"` before cloning.)

```bash
mkdir -p "$HOME/Blockchain-Lab"
cd "$HOME/Blockchain-Lab"
git clone https://github.com/Sajid-Mahir/Fabric_Asset_Trading_dApp.git
cd "$HOME/Blockchain-Lab/Fabric_Asset_Trading_dApp"
unset FABRIC_NETWORK_DIR FABRIC_CHANNEL TRADING_RUNTIME
npm ci
```

The Fabric Samples checkout supplies network tools. The `Fabric_Asset_Trading_dApp` folder contains the DApp you edit. Clearing the network overrides selects this course network even if an earlier exercise set them, and `npm ci` installs dependencies from the course lockfile.

| In the course folder | What you use it for |
| --- | --- |
| [chaincode/trading.js](chaincode/trading.js), [chaincode/index.js](chaincode/index.js) | The JavaScript contract and its exported entry point. Peers execute these functions. |
| [server/routes.js](server/routes.js), [server/gateway.js](server/gateway.js) | Express maps HTTP requests to Fabric operations. Gateway loads each desk’s identity and connects to its peer. |
| [public/index.html](public/index.html), [public/app.js](public/app.js) | Browser forms, buttons and HTTP requests. |
| [scripts/](scripts/) | Network startup, channel membership, deployment and pause. |
| `.runtime/` | Generated on first use. Holds this installation’s certificates, keys and network artifacts. Keep it with the ledger volumes and out of submissions. |

### Lab 1 handoff · Use the right network

The intro and trading networks use the same standard container names and ports. A stopped container still owns its name. Also, `mychannel` in one installation and `mychannel` in another are **two independent ledgers**. Reusing the name does not bring the `basic` assets into this lab.

In **Terminal A**, run this read-only preview. It recognizes the installations by their Compose working directories. If your *intro* checkout is in a different location from your tool installation, use the handoff path note below.

```bash
bash scripts/select-network.sh trading
```

- **Only “Preview complete”** means the names are free or already belong to this trading lab. Continue to Checkpoint 1. This includes an ordinary rerun on your own paused trading network.
- **“Park intro container …” or “Restore trading container name …”** means there is a handoff to perform. Once everyone using the intro network has finished, close its foreground apps. In Terminal A, run the command below. It stops and renames the recognized intro containers, retaining their volumes, certificates and channel. It restores any parked trading container names. You can reverse the handoff at the end.
- **“Unrecognized owner …”** means another installation holds a name. Compare the reported path with the class checkout. For an intro checkout in a different location, prefix **both** helper commands with `FABRIC_SAMPLES=/absolute/path/to/intro/fabric-samples`. If another group owns the network, use a separate lab VM or have that group complete the handoff.

**Only after reviewing a handoff in the preview**, apply it from Terminal A.

```bash
bash scripts/select-network.sh trading --apply
```

After the classroom reset, or when resuming your own installation, there is nothing further to delete. The FabCar wallet cleanup was specific to that app. Here enrollment is under `.runtime/`. A Docker-wide prune or volume wipe can erase other groups’ ledgers.

> **Do not run `./network.sh down` once you have a trading network you want to preserve.** Upstream `network.sh down` removes every Docker container labeled `service=hyperledger-fabric` — including paused or parked `bracassetlab` containers. Use `npm run pause` to pause this lab, and use `scripts/select-network.sh` to switch between the intro lab and this trading lab safely.

## Checkpoint 1 · Find the two members of the channel

In **Terminal A**, from the course folder, start the course-managed network. Run the membership command after startup succeeds.

```bash
npm run network && npm run channel:members
```

The first command stages the official test network, starts an orderer, two peers, three CAs (one per organization including the orderer organization) and two CouchDB instances, then creates or resumes `mychannel`. Look for **Both peers can read mychannel**. The second command fetches the latest channel configuration block and prints its application organizations. On a new ledger you should see `Org1MSP` and `Org2MSP`. The ordering organization is in a separate part of the configuration. On a reused three-org ledger, seeing `Org3MSP` already is correct.

You should see output similar to the terminal below (`npm run network`, `npm run channel:members`, and `docker ps`):

![Checkpoint 1 — Network startup, channel members, and running Docker containers](./_readme-image/01_network_and_members.png)

> [!IMPORTANT]
> **Checkpoint 1 — Show the instructor** the membership output (`Org1MSP` and `Org2MSP`). Point to one peer and the orderer in `docker ps`. Which holds a copy of the world state? Which puts transactions in order?

## Checkpoint 2 · Add one chaincode query and deploy it

The starter already trades assets. Add a small feature that a desk can call: given an asset ID, return its current owner. This is a read, so asking for the owner should never create a block. You will write one JavaScript method and one HTTP route. If you already completed these edits on this copy, check them in place and continue to deployment.

**Editor → `chaincode/trading.js`.** Find `class AssetTrading extends Contract`. Inside that class, paste the following **immediately above** `async ReadAsset(ctx, id)`. Save. The existing `readAsset` helper looks up the ledger key and rejects missing assets. Return JSON because the server’s read helper decodes JSON.

```javascript
    async ReadOwner(ctx, id) {
        const asset = await readAsset(ctx, id);
        return JSON.stringify({ id: asset.id, owner: asset.owner });
    }
```

**Editor → `server/routes.js`.** Inside `appFor`, find the existing `app.get('/api/assets/:id/terms', …)` route. Paste the following **directly above that route**, after the existing asset read route. Save. `read` evaluates the named function through this desk’s peer.

```javascript
    app.get('/api/assets/:id/owner', async (req, res) => {
        res.json(await read('ReadOwner', [req.params.id]));
    });
```

**Terminal A → course folder.** Check both files, then deploy. Continue when the command exits successfully.

```bash
node --check chaincode/trading.js && node --check server/routes.js && npm run deploy
```

The deployment packages the JavaScript chaincode as `bractrade`, installs it on the two peers, collects organization approvals and commits its **definition** to `mychannel`. This makes the named contract available to the DApp. An unchanged package can report that it is already deployed. Upgrading the definition on the same channel retains existing asset keys.

![Checkpoint 2 — Syntax check and bractrade chaincode deployment on mychannel](./_readme-image/02_deploy_chaincode.png)

> [!IMPORTANT]
> **Checkpoint 2 — Show the instructor** your `ReadOwner` method, its matching route and the committed or already-deployed definition. You will test the returned owner in Checkpoint 3.

## Checkpoint 3 · List once, read from two peers

Open **Terminal B** for the seller and buyer web servers. Run the following and leave it running. In this and each new terminal use the same course folder and a shell with Node 22 available.

```bash
cd "$HOME/Blockchain-Lab/Fabric_Asset_Trading_dApp"
npm start
```

1. Open the [Org1 seller desk](http://127.0.0.1:3101) and [Org2 buyer desk](http://127.0.0.1:3102) in separate tabs. Read each header. Both say `mychannel`, but the MSP and peer hostname differ. On this PC, the port determines which enrolled `User1` the server signs as. In class you control all the desks.
2. At Org1, open **List a new asset**, enter `LOOM-01` and `Handloom machine`, then **List asset**. On a reused ledger, choose an unused ID such as `LOOM-02`. Use your chosen ID throughout.

![Checkpoint 3 — Org1 seller desk after listing LOOM-01](./_readme-image/03_org1_seller_listed.png)

3. At Org2, click **Refresh ledger**, then click your asset ID. Both desks should show `Org1MSP` and `LISTED`. Each query goes to that desk’s own peer. If a peer is catching up, refresh again.

![Checkpoint 3 — Org2 buyer desk reading LOOM-01 from peer0.org2.example.com](./_readme-image/04_org2_buyer_listed.png)

**Terminal A → test the route you wrote.** Set `ASSET` to the exact ID you listed. Keep this terminal open for the remaining commands that use the variable.

```bash
ASSET=LOOM-01
curl -fsS "http://127.0.0.1:3101/api/assets/$ASSET/owner" | jq
curl -fsS "http://127.0.0.1:3102/api/assets/$ASSET/owner" | jq
```

![Checkpoint 3 — Matching ReadOwner JSON responses from Org1 and Org2 peers](./_readme-image/05_owner_route_curl.png)

> [!IMPORTANT]
> **Checkpoint 3 — Show the instructor** both responses. The ID and owner should match. `npm start` normally prints the desk addresses and then stays quiet. The response from the other peer is evidence that the write reached the network.

## Checkpoint 4 · Admit an auditor to the same channel

Before joining Org3, predict what it should learn about a sale that already exists. A warehouse auditor needs the asset and its owner. It has no business reason to quote a price or authorize the transfer.

**Terminal A → add Org3.** Run this only after `npm run deploy` succeeded. Wait for the join to finish before opening the auditor server. On a resumed installation the same command starts the saved Org3 services and checks its chaincode package.

```bash
npm run auditor:join && npm run channel:members
```

The join updates channel configuration, starts an Org3 CA and peer, and gets that peer onto `mychannel` with `bractrade` available for queries. Look for **Org1MSP, Org2MSP and Org3MSP**. The channel name stays the same. Org3 can now catch up from earlier public blocks, including the listing created before it joined. Approval of the chaincode definition for Org3 is separate from the endorsements required to settle a particular asset.

Open **Terminal C** for the auditor desk. Run the following and leave it running.

```bash
cd "$HOME/Blockchain-Lab/Fabric_Asset_Trading_dApp"
npm run auditor
```

Open the [Org3 auditor desk](http://127.0.0.1:3103), refresh and select your asset. Check that the header names `peer0.org3.example.com`. You should see `Org1MSP` and `LISTED`. To test what enforces the auditor’s permissions, send requests directly to its API using the next block.

![Checkpoint 4 — Org3 auditor desk catching up on the existing LOOM-01 listing](./_readme-image/06_org3_auditor_listed.png)

**Terminal A → use the existing `ASSET` variable while the listing is still open.** The first request reads the public record. The second requests private terms. The third asks for a transfer signed by Org3. The `-i` option also prints each HTTP status.

```bash
curl -i "http://127.0.0.1:3103/api/assets/$ASSET"
curl -i "http://127.0.0.1:3103/api/assets/$ASSET/terms"
curl -i -H 'Content-Type: application/json' -d '{}' "http://127.0.0.1:3103/api/assets/$ASSET/settle"
```

![Checkpoint 4 — Org3 joining mychannel and API responses proving 200 public read vs 409 private and settle rejections](./_readme-image/07_org3_access_control.png)

> [!IMPORTANT]
> **Checkpoint 4 — Show the instructor** one `200` and two `409` responses. The public read returns the asset. The private query reports an unknown trading organization, and settlement is restricted to the current owner. A hidden browser button alone could never enforce those rules. The chaincode checks the client’s MSP, and Fabric distributes each private price only to its collection’s organization.

| On `mychannel` | Org1 · seller | Org2 · buyer | Org3 · auditor |
| --- | --- | --- | --- |
| Read the public listing, owner and settled receipt | Yes | Yes | Yes |
| Create a listing | Yes | No | No |
| Record or retrieve private terms | Own asking terms | Own buying terms | Neither |
| Request this sale’s settlement | Yes, while it owns the listing | No | No |
| Peer endorsement required for the settlement write | Yes | Yes | No |

## Checkpoint 5 · Prove the trade rule with two prices

Select the same asset in the Org1 and Org2 tabs. Think of the **trade code** as a random secret the two parties exchange directly. The contract stores the asset ID, price and code together in each organization’s private collection. Equal inputs give equal hashes. The random code also makes guessing a small price from a public hash harder.

| Step | Desk and action | Observe before continuing |
| --- | --- | --- |
| 1 | **Org1** · Enter **110** taka. Click **Generate code**, **Copy code**, then **Save my terms**. Keep this code for the whole trade. | **Read my saved terms** returns 110 at Org1. At Org2, the same button reports no terms for its organization. |
| 2 | **Org2** · Enter **100** taka, paste the copied code, then **Save my terms**. | Reading saved terms now shows 100 at Org2 and 110 at Org1. Repeat the auditor’s private query from Checkpoint 4. It still returns 409 with both prices now present. |
| 3 | **Org1** · Click **Verify and transfer**. | The agreement differs. Refresh the ledger. Org1 still owns the `LISTED` asset. |
| 4 | **Org1** · Change its asking price to **100**, keep the **same code**, and **Save my terms** again. Click **Verify and transfer**. | The seller desk shows `SETTLED`, owner `Org2MSP` and a settlement transaction ID. |
| 5 | **Org2 and Org3** · Click **Refresh ledger**, then select the asset. | Compare the transaction ID and owner on all three desks. The auditor’s public record has no price or code. |

If copying to the clipboard is unavailable, select the generated code and copy it manually. If the prices match but settlement still fails, compare the saved codes at the two trading desks.

**Expected screens during Checkpoint 5:**

- **Step 3 — Mismatched prices (`110` vs `100`) rejected on Org1:** ownership stays `Org1MSP` and status remains `LISTED`.

![Checkpoint 5 — Rejected settlement on Org1 when asking price 110 differs from buyer price 100](./_readme-image/08_org1_mismatch_rejected.png)

- **Step 4 — Matching prices (`100` vs `100`) settled on Org1:** ownership transfers to `Org2MSP` with a committed settlement transaction ID.

![Checkpoint 5 — Settled transfer on Org1 showing owner Org2MSP and settlement transaction ID](./_readme-image/09_org1_settled.png)

- **Step 5 — Settled receipt on Org3 auditor:** matches the exact owner and transaction ID, while keeping the private price and trade code hidden.

![Checkpoint 5 — Org3 auditor desk showing the settled receipt with matching transaction ID and no private price](./_readme-image/10_org3_auditor_settled.png)

**Follow one button through the code.** In [public/app.js](public/app.js), find `byId('settle').onclick`. It posts to `/api/assets/:id/settle`. In [server/routes.js](server/routes.js), find `contract.submit('SettleTrade'`. The route requests endorsements from both MSPs. In [chaincode/trading.js](chaincode/trading.js), find `SettleTrade`. It checks the signed caller, compares the two private-data hashes, and writes the owner, status and transaction ID. `CreateAsset` set the endorsement rule on this asset key when it was first listed.

**Where the private price went.** `RecordTerms` receives the price and code through the proposal’s `transientData` and stores them with `putPrivateData` in `_implicit_org_Org1MSP` or `_implicit_org_Org2MSP`. The public channel records hashes. Both endorsers can check those hashes during settlement without either peer receiving the other’s private price. A successful settlement reveals that the recorded terms matched. [Fabric private data](https://hyperledger-fabric.readthedocs.io/en/release-2.5/private-data/private-data.html)

> [!IMPORTANT]
> **Checkpoint 5 — Show the instructor** the failure with 110 versus 100 and the receipt after 100 versus 100. Explain who *requested* the successful trade and which two peers had to *endorse* the public ownership change.

## Checkpoint 6 · Audit the state and prove persistence

**Browser → inspect both trading peers.** Open the [Org1 CouchDB viewer](http://127.0.0.1:5984/_utils/) and the [Org2 CouchDB viewer](http://127.0.0.1:7984/_utils/). Use the local sample login `admin` / `adminpw`. In each viewer open `mychannel_bractrade` and select the document `asset:LOOM-01`, substituting your ID. Compare `owner`, `status` and `transactionId` with the auditor’s receipt. Use the viewers to inspect data. Submit changes through the DApp so Fabric can validate them.

![Checkpoint 6 — Org1 CouchDB Fauxton viewer showing asset:LOOM-01 world state in mychannel_bractrade](./_readme-image/11_couchdb_world_state.png)

CouchDB is a peer’s **world state**: the latest value for each key. The peer also keeps the channel’s **block history**, so seeing the buyer as current owner does not erase the earlier listing. The Org3 peer in this lab uses LevelDB for world state. Its auditor desk can read the same public record without a third CouchDB dashboard.

**Terminal A → save your evidence.** Record the asset ID and the settlement transaction ID in your notes. This request reads them through the auditor.

```bash
curl -fsS "http://127.0.0.1:3103/api/assets/$ASSET" | jq '{id, owner, status, transactionId}'
```

**Pause.** Press **Ctrl+C in Terminal B and Terminal C** to close both Node processes. Then in **Terminal A**, run the following. Docker services can keep running after a terminal closes. Pausing the services retains the ledger, enrollment and current state.

```bash
npm run pause
ss -ltn '( sport = :3101 or sport = :3102 or sport = :3103 )'
docker ps --filter network=bracassetlab_test --format '{{.Names}}'
```

The port table should show only its header and the last command should print no container names. A previously opened tab can still display its last rendered page. A fresh API request needs a running desk.

![Checkpoint 6 — Saved settlement receipt from Org3 API and clean pause verification](./_readme-image/12_pause_and_evidence.png)

**Resume on the same PC and from the same folder.** In **Terminal A**, run the following, in order. The deploy check reuses the existing definition if the course chaincode is unchanged.

```bash
npm run network && npm run deploy && npm run auditor:join
```

Start `npm start` in **Terminal B**, then `npm run auditor` in **Terminal C**. Refresh the auditor page or repeat the evidence request in Terminal A.

> [!IMPORTANT]
> **Checkpoint 6 — Show the instructor** that the same asset has the same owner and exact transaction ID as before the pause. At the end, close both servers and run `npm run pause` again.

## Reruns and recovery

| What you see or want | What to do |
| --- | --- |
| A new trade on a working or paused network | Resume if necessary. Use a fresh asset ID. Once an asset settles the contract closes that sale. Keep the earlier asset as evidence. |
| A genuinely empty ledger for a new cohort | On a dedicated classroom PC, follow Section 1 of the [Fabric Lab Fixer & Verification Guide](https://docs.google.com/document/d/1af4qsUQM3wzoAD16syrtiSHanK3I0cjP0mC5mwavjZE/edit?tab=t.0). On a personal PC, use a fresh VM or separate Docker installation. For this lab a new sale only needs a new ID. Removing `.runtime/` alone strands the existing ledger without its identities. |
| `belongs to another network`, port in use, or a stopped peer with the expected name | Run the **Lab 1 handoff** preview. Use `docker ps -a` to see stopped containers. The setup checks the owning folder before using a peer. |
| Channel already exists, already joined, or a previous setup stopped halfway | From the original course folder rerun `npm run network`. On incomplete setup it checks the orderer for `mychannel` and can recover its original block. After success, run `npm run channel:members`. A local file or the channel name alone cannot establish which network owns the channel. |
| Definition already exists, or `bractrade` is unavailable | Run `npm run deploy` after the network is ready. The same version is reused. Changed contract source needs an upgraded definition. The intro contract is named `basic`. |
| `SERVICE_UNAVAILABLE`, then `ENOENT … org3 … signcerts` | Complete `npm run network` and `npm run deploy`, then rerun `npm run auditor:join` and wait for success. The orderer may take a moment to serve blocks. Start the auditor desk last. If the join keeps failing, inspect `docker logs --tail 50 orderer.example.com` and the **first** join error. |
| Dashboard loads but an asset is missing | Check the desk’s channel and peer, refresh, and confirm the exact ID. Look in `mychannel_bractrade` on the managed network. `mychannel_basic` belongs to the previous lab. |
| `404` on the new owner route, unknown `ReadOwner`, or a write times out | For an Express edit, restart the affected Node server. For a chaincode edit, run `npm run deploy`, rerun `npm run auditor:join` if using Org3, then restart the desks. For a browser edit, reload. After a timeout, read the asset or your private terms before submitting again. |
| `403` when opening a desk or calling its API | Use `http://127.0.0.1:3101` (or `3102` / `3103`), not `localhost`. Each desk validates the exact `127.0.0.1:<port>` Host header. |
| All three pages still appear after closing a terminal | Run `ss -ltnp '( sport = :3101 or sport = :3102 or sport = :3103 )'`. One Node process serves the two trading ports and another serves the auditor. Close each from its own terminal. |
| `permission denied` connecting to `/var/run/docker.sock` | Never use `sudo` with Fabric. Run `sudo systemctl enable --now docker && sudo usermod -aG docker "$USER" && newgrp docker` in each open terminal (or sign out and back in for all terminals), run `unset DOCKER_HOST` if set, then confirm `docker info`. |

**Returning to the intro lab later.** First stop the two Node servers and pause the trading network. Preview `bash scripts/select-network.sh intro` and then run `bash scripts/select-network.sh intro --apply` from the course folder. This releases the trading names and restores the saved intro names. If Lab 1 was parked, start its saved CA containers with `docker compose -f compose/compose-ca.yaml start` from its original test-network folder, then run `./network.sh up -ca` there (include `-s couchdb` if that was its original database). A parked channel retains its earlier blocks. The trading handoff reverses this switch the next time you return. Do not run `./network.sh down` while you have a trading network you want to preserve — `./network.sh down` and the old FabCar recovery handout are teardown tools and remove Fabric containers and ledger data.

**Extra checks for an instructor.** For offline contract checks, run `npm ci --prefix chaincode` followed by `npm test`. With both trading desks live, `npm run test:live` creates one uniquely named asset and exercises a complete trade and rejection cases. The auditor checks in Checkpoint 4 use the real third desk separately.

## Architecture · Trace a transfer from the desk to the ledger

The three browser tabs are three views of one application. Each desk talks to its own peer through its server-side identity. For settlement, the seller’s Gateway obtains both endorsements. The ordered block then reaches every peer on `mychannel`.

```mermaid
flowchart TB
    seller["Org1 seller · browser 3101"]
    buyer["Org2 buyer · browser 3102"]
    audit["Org3 auditor · browser 3103"]
    api1["Express + Gateway · Org1 User1"]
    api2["Express + Gateway · Org2 User1"]
    api3["Express + Gateway · Org3 User1"]
    seller -->|HTTP| api1
    buyer -->|HTTP| api2
    audit -->|HTTP| api3

    subgraph channel["mychannel · shared public asset and settlement receipt"]
        p1["Org1 peer · bractrade"]
        p2["Org2 peer · bractrade"]
        p3["Org3 peer · bractrade"]
        order["Ordering service"]
        order -->|ordered blocks| p1
        order -->|ordered blocks| p2
        order -->|ordered blocks| p3
    end

    api1 -->|signed request| p1
    api2 -->|signed request| p2
    api3 -->|public query| p3
    p1 <-->|settlement endorsements| p2
    p1 -->|endorsed transaction via Gateway| order
    p1 --- db1["CouchDB · public state + Org1 private collection"]
    p2 --- db2["CouchDB · public state + Org2 private collection"]
    p3 --- db3["LevelDB · public asset state"]
```

Read the diagram from the seller’s button down. **Express** chooses the signer. **Chaincode** checks the owner and the agreement. **Both trading peers** endorse the proposed public write. **The orderer** sequences it. **All three peers** validate the block and update their own public state for a valid transaction. Only the two trading organizations hold their respective private terms. The CAs issue identities during setup and enrollment, outside this per-trade path. [Fabric Gateway](https://hyperledger-fabric.readthedocs.io/en/latest/gateway.html) · [Fabric ledger](https://hyperledger-fabric.readthedocs.io/en/latest/ledger/ledger.html)
